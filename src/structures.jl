# negFIN data structures.

# ============================================================================
# Structures used by src/algorithm/negfin.jl
# ============================================================================

"""N-info of a BMC-tree node: the pair (bitmap-code, count) — Definition 8."""
struct NInfo
    bitmap::BitVector   # reference to the BMC node's bitmap (not copied)
    count::Int
end

"""BMC-tree node — Definition 6."""
mutable struct BMCNode
    item::Int                       # index of the item in L1 (0 = root)
    count::Int
    bitmap::BitVector               # BMC(node-path)
    children::Dict{Int,BMCNode}     # item index => node con
end

BMCNode(item::Int, nf::Int) = BMCNode(item, 0, falses(nf), Dict{Int,BMCNode}())

"""Node of the frequent itemset tree (set-enumeration tree) — Algorithm 4."""
struct FITNode
    item::Int                   # item just added (first item of the itemset)
    itemset::Vector{Int}        # item indices, newest item first
    support::Int
    negnodeset::Vector{NInfo}   # NegNodeset(itemset); empty for level-1 nodes
end
