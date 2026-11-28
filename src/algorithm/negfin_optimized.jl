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
        # Every count is positive, so the sum cannot decrease in later steps.
        loss > max_loss && break
        push!(buffer, ni)
    end
    return buffer, loss
end

negfin_optimized(db, min_support::Float64) = mine_negfin(db, min_support, Int[], NInfo[])
negfin_optimized(db, min_support) = throw(invalid_minsup_type(min_support))
