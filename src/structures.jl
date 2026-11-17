# Các cấu trúc dữ liệu của negFIN.

# ============================================================================
# Bản cơ bản (src/algorithm/negfin_basic.jl)
# ============================================================================

"""N-info của một node trong BMC-tree: cặp (bitmap-code, count) — Definition 8."""
struct NInfo
    bitmap::BitVector   # tham chiếu tới bitmap của node BMC (không copy)
    count::Int
end

"""Node của BMC-tree — Definition 6."""
mutable struct BMCNode
    item::Int                       # index của item trong L1 (0 = root)
    count::Int
    bitmap::BitVector               # BMC(node-path)
    children::Dict{Int,BMCNode}     # item index => node con
end

BMCNode(item::Int, nf::Int) = BMCNode(item, 0, falses(nf), Dict{Int,BMCNode}())

"""Node của cây itemset phổ biến (set-enumeration tree) — Algorithm 4."""
struct FITNode
    item::Int                   # item vừa thêm vào (item đầu tiên của itemset)
    itemset::Vector{Int}        # các index item, item mới nhất đứng đầu
    support::Int
    negnodeset::Vector{NInfo}   # NegNodeset(itemset); rỗng với node mức 1
end
