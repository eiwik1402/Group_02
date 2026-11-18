function transaction_indices(tx, index_of, buffer::Vector{Int})
    empty!(buffer)
    for item in tx
        i = get(index_of, item, 0)
        i == 0 || push!(buffer, i)
    end
    sort!(buffer)
    unique!(buffer)
    return Iterators.reverse(buffer)
end

function candidate_loss(nodes, bit, present, max_loss, buffer::Vector{NInfo})
    empty!(buffer)
    loss = 0
    for ni in nodes
        ni.bitmap[bit] == present || continue
        loss += ni.count
        # Mọi count đều dương, nên tổng không thể giảm ở các bước sau.
        loss > max_loss && break
        push!(buffer, ni)
    end
    return buffer, loss
end

"""
    negfin_optimized(db, min_support)

Trả về các `(itemset, support)` như `negfin_basic`. Tái sử dụng vùng nhớ xử lý
giao dịch và dừng quét NegNodeset khi support của ứng viên chắc chắn dưới ngưỡng.
"""
negfin_optimized(db, min_support::Real) = mine_negfin(db, min_support, Int[], NInfo[])
