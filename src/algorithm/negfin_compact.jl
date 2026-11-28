"""Each node is identified by its index in `counts`."""
struct CompactBMC
    counts::Vector{Int}
    bitmaps::Vector{UInt64}
    words_per_node::Int
end

struct CompactFITNode
    item::Int
    support::Int
    negnodeset::Vector{Int}
end

function build_compact_nodesets(db, index_of)
    nf = length(index_of)
    words = cld(nf, 64)
    tree = CompactBMC([0], zeros(UInt64, words), words)
    nodesets = [Int[] for _ in 1:nf]
    # The edge table is only needed while building the tree. Nodesets store node indices.
    edges = Dict{Tuple{Int,Int},Int}()
    indices = Int[]

    for transaction in db
        parent = 1
        for item in transaction_indices(transaction, index_of, indices)
            edge = (parent, item)
            node = get(edges, edge, 0)
            if node == 0
                push!(tree.counts, 0)
                node = length(tree.counts)
                edges[edge] = node

                offset = (node - 1) * words
                resize!(tree.bitmaps, offset + words)
                copyto!(tree.bitmaps, offset + 1, tree.bitmaps, (parent - 1) * words + 1, words)
                bit = item - 1
                tree.bitmaps[offset + (bit ÷ 64) + 1] |= UInt64(1) << (bit % 64)
                push!(nodesets[item], node)
            end
            tree.counts[node] += 1
            parent = node
        end
    end
    return tree, nodesets
end

function compact_candidate_loss!(buffer, tree::CompactBMC, nodes, item, present, max_loss)
    empty!(buffer)
    loss = 0
    bit = item - 1
    word = (bit ÷ 64) + 1
    mask = UInt64(1) << (bit % 64)

    @inbounds for node in nodes
        has_item = (tree.bitmaps[(node - 1) * tree.words_per_node + word] & mask) != 0
        has_item == present || continue
        loss += tree.counts[node]
        loss > max_loss && break
        push!(buffer, node)
    end
    return loss
end

function emit_promoted_itemsets!(emit::F, search, support) where {F}
    (; path, selected, itemset, items) = search
    resize!(selected, sum(group -> length(last(group)), path; init = 0))
    fill!(selected, false)
    emitted = 0
    while true
        empty!(itemset)
        offset = length(selected)
        for (item, promoted) in Iterators.reverse(path)
            push!(itemset, items[item])
            offset -= length(promoted)
            for (i, optional_item) in enumerate(promoted)
                selected[offset + i] && push!(itemset, items[optional_item])
            end
        end
        emit(itemset, support)
        emitted += 1

        # The binary counter uses separate bits, in the subset order of all_subsets.
        # Items promoted at the parent node change before items at the child node.
        bit = 1
        while bit <= length(selected) && selected[bit]
            selected[bit] = false
            bit += 1
        end
        bit > length(selected) && return emitted
        selected[bit] = true
    end
end

function visit_compact!(emit::F, node::CompactFITNode, siblings, search) where {F}
    (; path, nodesets, tree, min_support, candidate) = search
    children = CompactFITNode[]
    promoted = Int[]
    first_level = isempty(path)
    max_loss = node.support - min_support
    for sibling in siblings
        source, item, present = candidate_source(node, sibling, first_level, nodesets)
        loss = compact_candidate_loss!(candidate, tree, source, item, present, max_loss)
        if loss == 0
            push!(promoted, sibling.item)
        elseif loss <= max_loss
            push!(children, CompactFITNode(sibling.item, node.support - loss, copy(candidate)))
        end
    end

    push!(path, (node.item, promoted))
    emitted = emit_promoted_itemsets!(emit, search, node.support)
    for (i, child) in enumerate(children)
        emitted += visit_compact!(emit, child, @view(children[i+1:end]), search)
    end
    pop!(path)
    return emitted
end

"""
    negfin_compact(db, min_support::Float64)
    negfin_compact(emit, db, min_support::Float64) -> Int

Mine every frequent itemset with an index-based BMC-tree and a shared bitmap.
The two-argument form returns `(itemset, support)` pairs. The callback form calls
`emit(items, support)` for each itemset and returns the number emitted. The algorithm reuses
`items` between calls, so the callback must copy the vector if it wants to keep the result.
"""
function negfin_compact(emit::F, db::AbstractVector{<:AbstractVector{T}}, min_support::Float64) where {F,T}
    minsup_count = min_support_count(length(db), min_support)
    items, supports = frequent_item_order(db, minsup_count)
    isempty(items) && return 0
    index_of = Dict(item => i for (i, item) in enumerate(items))
    tree, nodesets = build_compact_nodesets(db, index_of)
    search = (; items, nodesets, tree, min_support = minsup_count,
              path = Tuple{Int,Vector{Int}}[], selected = Bool[], itemset = T[], candidate = Int[])

    roots = [CompactFITNode(i, supports[i], Int[]) for i in eachindex(items)]
    emitted = 0
    for (i, node) in enumerate(roots)
        emitted += visit_compact!(emit, node, @view(roots[i+1:end]), search)
    end
    return emitted
end

function negfin_compact(db::AbstractVector{<:AbstractVector{T}}, min_support::Float64) where {T}
    result = Tuple{Vector{T},Int}[]
    negfin_compact(db, min_support) do items, support
        push!(result, (copy(items), support))
    end
    return result
end

negfin_compact(db, min_support) = throw(invalid_minsup_type(min_support))
negfin_compact(emit, db, min_support) = throw(invalid_minsup_type(min_support))
