# ============================================================================
# Đọc / ghi theo định dạng SPMF
#   Input : mỗi dòng một giao dịch, các item (số nguyên) cách nhau dấu cách.
#           Dòng trống và dòng bắt đầu bằng '#', '%', '@' được bỏ qua (như SPMF).
#   Output: mỗi dòng một itemset: "1 3 5 #SUP: 42"
# ============================================================================

is_skipped_line(s::AbstractString) = isempty(s) || first(s) in ('#', '%', '@')

"""Đọc CSDL giao dịch dạng SPMF."""
function read_spmf(path::AbstractString)
    db = Vector{Vector{Int}}()
    for line in eachline(path)
        s = strip(line)
        is_skipped_line(s) && continue
        push!(db, [parse(Int, tok) for tok in split(s)])
    end
    return db
end

invalid_minsup_type(minsup) =
    ArgumentError("minsup phải có kiểu Float64, nhận được $(typeof(minsup))")

"""
Ngưỡng support tuyệt đối cho minsup kiểu Float64 trong (0, 1].
Itemset P phổ biến ⇔ support(P) ≥ giá trị này.
"""
function min_support_count(ntrans::Integer, minsup::Float64)
    0.0 < minsup <= 1.0 || throw(ArgumentError("minsup phải nằm trong (0, 1], nhận được: $minsup"))
    ntrans >= 0 || throw(ArgumentError("số giao dịch phải không âm, nhận được: $ntrans"))
    low, high = 1, max(1, ntrans)
    minsup == 1.0 && return high
    while low < high
        mid = low + (high - low) ÷ 2
        # So sánh hai tỷ lệ Float64 để giữ itemset đúng ngưỡng, ví dụ 7/100 ≥ 0.07.
        if Float64(mid // ntrans) >= minsup
            high = mid
        else
            low = mid + 1
        end
    end
    return low
end

min_support_count(ntrans::Integer, minsup) = throw(invalid_minsup_type(minsup))

"""Đọc minsup dạng "0.4" hoặc "40%" thành Float64."""
function parse_minsup(s::AbstractString)
    value = strip(s)
    if endswith(value, "%")
        percentage = strip(chop(value))
        decimal = match(r"^([+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+))(?:[eE]([+-]?[0-9]+))?$", percentage)
        v = if decimal === nothing
            number = tryparse(Float64, percentage)
            number === nothing ? nothing : number / 100
        else
            # Dịch số mũ trước khi đổi sang Float64 để chỉ làm tròn một lần.
            exponent = decimal[2] === nothing ? 0 : parse(BigInt, decimal[2])
            tryparse(Float64, string(decimal[1], 'e', exponent - 2))
        end
    else
        v = tryparse(Float64, value)
    end
    if v === nothing || !(0.0 < v <= 1.0)
        throw(ArgumentError("minsup phải là tỷ lệ trong (0, 1] hoặc phần trăm trong (0%, 100%], nhận được: $(repr(s))"))
    end
    return v
end

"""Ghi một itemset theo định dạng SPMF (item sắp tăng dần)."""
write_itemset(io::IO, items, support::Integer) = write_sorted_itemset(io, sort(items), support)

function write_sorted_itemset(io::IO, items, support::Integer)
    join(io, items, ' ')
    print(io, " #SUP: ", support, '\n')
end

"""Ghi toàn bộ kết quả ra file / IO theo định dạng SPMF."""
function write_spmf(io::IO, results)
    for (items, sup) in results
        write_itemset(io, items, sup)
    end
end
# Kết quả trả về từ các miner dùng chung một buffer sắp xếp khi ghi.
function write_spmf(io::IO, results::AbstractVector{Tuple{Vector{T},Int}}) where {T}
    sorted = T[]
    for (items, support) in results
        resize!(sorted, length(items))
        copyto!(sorted, items)
        write_sorted_itemset(io, sort!(sorted), support)
    end
end

write_spmf(path::AbstractString, results) = open(io -> write_spmf(io, results), path, "w")

"""
Đọc file kết quả SPMF thành Dict(itemset đã sắp => support).
Dùng để so khớp, nên thứ tự item và thứ tự dòng không quan trọng.
"""
function read_spmf_output(path::AbstractString)
    out = Dict{Vector{Int},Int}()
    for line in eachline(path)
        s = strip(line)
        is_skipped_line(s) && continue      # bản SPMF mới có header "@FILETYPE=...", "@SOURCE=..."
        lhs, rhs = split(s, "#SUP:")
        out[sort!([parse(Int, t) for t in split(lhs)])] = parse(Int, strip(rhs))
    end
    return out
end

"""Chuẩn hoá kết quả trong bộ nhớ về cùng dạng Dict để so khớp."""
to_dict(results) = Dict(sort(collect(items)) => sup for (items, sup) in results)
