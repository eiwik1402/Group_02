# ============================================================================
# Luồng chung của negFIN và các bước của bản cơ bản (Algorithm 1, 3, 4).
#
# Quy ước:
# - L1: item phổ biến sắp theo support KHÔNG GIẢM → index 1 = item ít phổ biến nhất.
# - Bit thứ index(i) trong bitmap-code ứng với item i;  i ≻ j ⇔ index(i) > index(j).
# - Itemset P = i_k … i_1 lưu item mới thêm ở ĐẦU vector.
# ============================================================================

# ============================================================================
# Bước 1: Xây dựng BMC-tree — Algorithm 1
# ============================================================================

function frequent_item_order(db::AbstractVector{<:AbstractVector{T}}, minsup_count::Int) where {T}
    # Dòng 1: quét DB để đếm support từng item (mỗi item chỉ đếm 1 lần / giao dịch)
    counts = Dict{T,Int}()
    for tx in db, item in unique(tx)
        counts[item] = get(counts, item, 0) + 1
    end

    # Dòng 2: L1 = item phổ biến sắp theo support không giảm
    frequent = [(item, c) for (item, c) in counts if c >= minsup_count]
    sort!(frequent; by = x -> (x[2], string(x[1])))   # tie-break để kết quả ổn định
    L1 = [x[1] for x in frequent]
    supports = [x[2] for x in frequent]
    return L1, supports
end

"""
Trả về (root, L1, supports) với `L1[k]` là item gốc có index k
và `supports[k]` là support của nó.
"""
function construct_bmc_tree(db::AbstractVector{<:AbstractVector{T}}, minsup_count::Int, index_buffer) where {T}
    L1, supports = frequent_item_order(db, minsup_count)
    nf = length(L1)
    index_of = Dict(item => k for (k, item) in enumerate(L1))

    # Dòng 3–6: root có bitmap toàn 0 (Property 3)
    root = BMCNode(0, nf)

    for tx in db
        # Dòng 8–9: bỏ item không phổ biến, sắp theo thứ tự ngược L1 (phổ biến nhất trước)
        idxs = transaction_indices(tx, index_of, index_buffer)

        # Dòng 10–22: chèn giao dịch vào cây
        current = root
        for i in idxs
            node = get(current.children, i, nothing)
            if node === nothing
                node = BMCNode(i, nf)
                # Property 4: bitmap(N) = bitmap(father) ∨ 2^index(i)
                node.bitmap .= current.bitmap
                node.bitmap[i] = true
                current.children[i] = node
            end
            node.count += 1
            current = node
        end
    end

    return root, L1, supports
end

transaction_indices(tx, index_of, ::Nothing) =
    sort!(unique(index_of[i] for i in tx if haskey(index_of, i)); rev = true)

"""Duyệt BMC-tree, gom N-info của mỗi node vào Nodeset của item nó giữ (Algorithm 3, dòng 4–6)."""
function build_nodesets(root::BMCNode, nf::Int)
    nodesets = [NInfo[] for _ in 1:nf]
    stack = collect(values(root.children))
    while !isempty(stack)
        node = pop!(stack)
        push!(nodesets[node.item], NInfo(node.bitmap, node.count))
        append!(stack, values(node.children))
    end
    return nodesets
end

# ============================================================================
# Bước 2 & 3: Xây cây itemset phổ biến — Algorithm 4
# ============================================================================

"""Sinh mọi tập con của `items` (kể cả tập rỗng)."""
function all_subsets(items::Vector{Int})
    subsets = [Int[]]
    for it in items
        append!(subsets, [[s; it] for s in subsets])
    end
    return subsets
end

function candidate_loss(nodes, bit, present, max_loss, ::Nothing)
    neg = NInfo[ni for ni in nodes if ni.bitmap[bit] == present]
    return neg, sum((ni.count for ni in neg); init = 0)
end

function candidate_source(node, sibling, first_level, nodesets)
    # Definition 10: ở mức 1, lấy node-path không chứa item của nút anh em.
    first_level && return nodesets[node.item], sibling.item, false
    # Property 7: ở mức sâu hơn, giữ phần NegNodeset của anh em có chứa item đang mở rộng.
    return sibling.negnodeset, node.item, true
end

"""
    construct_frequent_itemset_tree!(result, N, siblings, level, nodesets, minsup_count, fis_parent, candidate_buffer)

Mở rộng node `N` bằng các item của các node anh em bên phải (`siblings`, đều ≻ N.item).
- level == 1: NegNodeset(iP) lấy từ Nodeset(P) (Definition 10) — bước 2.
- level ≥ 2 : NegNodeset(ijX) lấy từ NegNodeset(iX) của node anh em (Property 7) — bước 3.
Mọi itemset phổ biến sinh ra được đẩy vào `result` dưới dạng (itemset, support).
"""
function construct_frequent_itemset_tree!(result, N::FITNode, siblings::AbstractVector{FITNode},
                                          level::Int, nodesets, minsup_count::Int,
                                          fis_parent::Vector{Vector{Int}}, candidate_buffer)
    children = FITNode[]
    equivalent_items = Int[]
    max_loss = N.support - minsup_count

    for S in siblings
        i = S.item
        nodes, bit, present = candidate_source(N, S, level == 1, nodesets)

        # Property 6 & 8: support(R) = support(P) − Σ count trong NegNodeset(R)
        neg, loss = candidate_loss(nodes, bit, present, max_loss, candidate_buffer)

        if loss == 0
            # Property 9 (superset equivalence): i là item được "promote"
            push!(equivalent_items, i)
        elseif loss <= max_loss
            # Node con cần giữ NegNodeset qua các lần tái sử dụng buffer.
            child_neg = candidate_buffer === nothing ? neg : copy(neg)
            push!(children, FITNode(i, [i; N.itemset], N.support - loss, child_neg))
        end
    end

    # Dòng 39–46: sinh các itemset phổ biến gắn với N (tất cả cùng support = N.support)
    pset = [[N.item; s] for s in all_subsets(equivalent_items)]
    fis_n = isempty(fis_parent) ? pset : [[p1; p2] for p1 in pset for p2 in fis_parent]
    for itemset in fis_n
        push!(result, (itemset, N.support))
    end

    # Dòng 47–50: đệ quy cho các node con; anh em bên phải của con thứ k là con k+1:end
    for (k, child) in enumerate(children)
        construct_frequent_itemset_tree!(result, child, @view(children[k+1:end]),
                                         level + 1, nodesets, minsup_count, fis_n, candidate_buffer)
    end
    return result
end

# ============================================================================
# Hàm chính — Algorithm 3
# ============================================================================

"""
    negfin_basic(db, min_support::Float64) -> Vector{Tuple{Vector{T},Int}}

Khai thác mọi itemset phổ biến trong cơ sở dữ liệu giao dịch `db`.
- `db`: vector các giao dịch, mỗi giao dịch là vector item.
- `min_support`: ngưỡng Float64 trong (0, 1]. Itemset phổ biến khi tỷ lệ
  giao dịch chứa nó đạt hoặc vượt ngưỡng.
Trả về danh sách (itemset, support tuyệt đối).
"""
negfin_basic(db, min_support::Float64) = mine_negfin(db, min_support, nothing, nothing)
negfin_basic(db, min_support) = throw(invalid_minsup_type(min_support))

function mine_negfin(db::AbstractVector{<:AbstractVector{T}}, min_support::Float64,
                     index_buffer, candidate_buffer) where {T}
    minsup_count = min_support_count(length(db), min_support)

    # Bước 1: BMC-tree, L1 và Nodeset của các 1-itemset
    root, L1, supports = construct_bmc_tree(db, minsup_count, index_buffer)
    nf = length(L1)
    nodesets = build_nodesets(root, nf)
    root = nothing   # BMC-tree không còn cần sau khi có Nodeset

    # Mức 1 của cây: mỗi item phổ biến là một node (theo thứ tự L1)
    level1 = [FITNode(k, [k], supports[k], NInfo[]) for k in 1:nf]

    # Bước 2 & 3: đệ quy xây cây; F được gom trong `result` (index item)
    result = Tuple{Vector{Int},Int}[]
    for (k, node) in enumerate(level1)
        construct_frequent_itemset_tree!(result, node, @view(level1[k+1:end]),
                                         1, nodesets, minsup_count, Vector{Int}[], candidate_buffer)
    end

    # Đổi index về item gốc
    return Tuple{Vector{T},Int}[(L1[itemset], sup) for (itemset, sup) in result]
end
