# ============================================================================
# Shared negFIN flow and the steps of the basic version (Algorithms 1, 3, 4).
#
# Conventions:
# - L1: frequent items sorted by NON-DECREASING support → index 1 = least frequent item.
# - Bit index(i) of a bitmap-code corresponds to item i;  i ≻ j ⇔ index(i) > index(j).
# - Itemset P = i_k … i_1 stores the newest item at the FRONT of the vector.
# ============================================================================

# ============================================================================
# Step 1: Build the BMC-tree — Algorithm 1
# ============================================================================

function frequent_item_order(db::AbstractVector{<:AbstractVector{T}}, minsup_count::Int) where {T}
    # Line 1: scan DB to count the support of each item (each item counted once per transaction)
    counts = Dict{T,Int}()
    for tx in db, item in unique(tx)
        counts[item] = get(counts, item, 0) + 1
    end

    # Line 2: L1 = frequent items sorted by non-decreasing support
    frequent = [(item, c) for (item, c) in counts if c >= minsup_count]
    sort!(frequent; by = x -> (x[2], string(x[1])))   # tie-break for stable results
    L1 = [x[1] for x in frequent]
    supports = [x[2] for x in frequent]
    return L1, supports
end

"""
Return (root, L1, supports) where `L1[k]` is the original item with index k
and `supports[k]` is its support.
"""
function construct_bmc_tree(db::AbstractVector{<:AbstractVector{T}}, minsup_count::Int, index_buffer) where {T}
    L1, supports = frequent_item_order(db, minsup_count)
    nf = length(L1)
    index_of = Dict(item => k for (k, item) in enumerate(L1))

    # Lines 3–6: root has an all-zero bitmap (Property 3)
    root = BMCNode(0, nf)

    for tx in db
        # Lines 8–9: drop infrequent items, sort in reverse L1 order (most frequent first)
        idxs = transaction_indices(tx, index_of, index_buffer)

        # Lines 10–22: insert the transaction into the tree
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

"""Traverse the BMC-tree and collect each node's N-info into the Nodeset of its item (Algorithm 3, lines 4–6)."""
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
# Steps 2 & 3: Build the frequent itemset tree — Algorithm 4
# ============================================================================

"""Generate every subset of `items` (including the empty set)."""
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
    # Definition 10: at level 1, take the node-paths that do not contain the sibling's item.
    first_level && return nodesets[node.item], sibling.item, false
    # Property 7: at deeper levels, keep the part of the sibling's NegNodeset that contains the extending item.
    return sibling.negnodeset, node.item, true
end

"""
    construct_frequent_itemset_tree!(result, N, siblings, level, nodesets, minsup_count, fis_parent, candidate_buffer)

Extend node `N` with the items of its right siblings (`siblings`, all ≻ N.item).
- level == 1: NegNodeset(iP) comes from Nodeset(P) (Definition 10) — step 2.
- level ≥ 2 : NegNodeset(ijX) comes from NegNodeset(iX) of the sibling node (Property 7) — step 3.
Every frequent itemset generated is pushed to `result` as (itemset, support).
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
            # Property 9 (superset equivalence): i is a "promoted" item
            push!(equivalent_items, i)
        elseif loss <= max_loss
            # Child nodes must keep their NegNodeset across buffer reuse.
            child_neg = candidate_buffer === nothing ? neg : copy(neg)
            push!(children, FITNode(i, [i; N.itemset], N.support - loss, child_neg))
        end
    end

    # Lines 39–46: generate the frequent itemsets attached to N (all with support = N.support)
    pset = [[N.item; s] for s in all_subsets(equivalent_items)]
    fis_n = isempty(fis_parent) ? pset : [[p1; p2] for p1 in pset for p2 in fis_parent]
    for itemset in fis_n
        push!(result, (itemset, N.support))
    end

    # Lines 47–50: recurse into the children; the right siblings of child k are children k+1:end
    for (k, child) in enumerate(children)
        construct_frequent_itemset_tree!(result, child, @view(children[k+1:end]),
                                         level + 1, nodesets, minsup_count, fis_n, candidate_buffer)
    end
    return result
end

# ============================================================================
# Main function — Algorithm 3
# ============================================================================

"""
    negfin_basic(db, min_support::Float64) -> Vector{Tuple{Vector{T},Int}}

Mine every frequent itemset in the transaction database `db`.
- `db`: vector of transactions, each transaction a vector of items.
- `min_support`: Float64 threshold in (0, 1]. An itemset is frequent when the share of
  transactions containing it meets or exceeds the threshold.
Return a list of (itemset, absolute support).
"""
negfin_basic(db, min_support::Float64) = mine_negfin(db, min_support, nothing, nothing)
negfin_basic(db, min_support) = throw(invalid_minsup_type(min_support))

function mine_negfin(db::AbstractVector{<:AbstractVector{T}}, min_support::Float64,
                     index_buffer, candidate_buffer) where {T}
    minsup_count = min_support_count(length(db), min_support)

    # Step 1: BMC-tree, L1 and the Nodesets of the 1-itemsets
    root, L1, supports = construct_bmc_tree(db, minsup_count, index_buffer)
    nf = length(L1)
    nodesets = build_nodesets(root, nf)
    root = nothing   # the BMC-tree is no longer needed once the Nodesets exist

    # Level 1 of the tree: each frequent item is a node (in L1 order)
    level1 = [FITNode(k, [k], supports[k], NInfo[]) for k in 1:nf]

    # Steps 2 & 3: build the tree recursively; F is collected in `result` (item indices)
    result = Tuple{Vector{Int},Int}[]
    for (k, node) in enumerate(level1)
        construct_frequent_itemset_tree!(result, node, @view(level1[k+1:end]),
                                         1, nodesets, minsup_count, Vector{Int}[], candidate_buffer)
    end

    # Map indices back to the original items
    return Tuple{Vector{T},Int}[(L1[itemset], sup) for (itemset, sup) in result]
end
