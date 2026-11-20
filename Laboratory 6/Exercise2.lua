local name = ...

local M = { IR_MIN = 12, IR_MAX = 16, MIN_GAP = 10 }
local BASES = "ACGT"
local COMPLEMENT = { A = "T", T = "A", C = "G", G = "C" }

math.randomseed(os.time())

local function randomDNA(length)
    local bases = {}
    for i = 1, length do
        local k = math.random(#BASES)
        bases[i] = BASES:sub(k, k)
    end
    return table.concat(bases)
end

local function reverseComplement(dna)
    return (dna:reverse():gsub(".", COMPLEMENT))
end

local function pairs_(s, a, b)
    return COMPLEMENT[s:sub(a, a)] == s:sub(b, b)
end

local function shuffle(list)
    for i = #list, 2, -1 do
        local j = math.random(i)
        list[i], list[j] = list[j], list[i]
    end
    return list
end

local function byPosition(a, b)
    if a.start ~= b.start then return a.start < b.start end
    return a.stop > b.stop
end

local function build()
    local elements, cursor = {}, math.random(20, 60)
    local function newIR() return randomDNA(math.random(M.IR_MIN, M.IR_MAX)) end
    local function add(start, stop, ir, case)
        elements[#elements + 1] = { start = start, stop = stop, length = stop - start + 1, ir = ir, irLength = #ir, case = case }
    end

    for _, case in ipairs(shuffle({ "sequential", "nested", "overlapping" })) do
        if case == "sequential" then
            for k = 1, 2 do
                local ir = newIR()
                local stop = cursor + 2 * #ir + math.random(M.MIN_GAP, 40) - 1
                add(cursor, stop, ir, "sequential")
                cursor = k == 1 and stop + math.random(5, 30) or stop
            end
        elseif case == "nested" then
            local outer, inner = newIR(), newIR()
            local innerStart = cursor + #outer + math.random(5, 25)
            local innerStop = innerStart + 2 * #inner + math.random(M.MIN_GAP, 30) - 1
            local stop = innerStop + math.random(5, 25) + #outer
            add(cursor, stop, outer, "nested (outer)")
            add(innerStart, innerStop, inner, "nested (inner)")
            cursor = stop
        else
            local a, b = newIR(), newIR()
            local bStart = cursor + #a + math.random(5, 20)
            local aStop = bStart + #b + math.random(5, 20) + #a - 1
            local bStop = aStop + math.random(5, 20) + #b
            add(cursor, aStop, a, "overlapping")
            add(bStart, bStop, b, "overlapping")
            cursor = bStop
        end
        cursor = cursor + math.random(15, 50)
    end

    local bases = {}
    local sequence = randomDNA(cursor + math.random(5, 40))
    for i = 1, #sequence do bases[i] = sequence:sub(i, i) end
    for _, e in ipairs(elements) do
        local right = reverseComplement(e.ir)
        for k = 1, e.irLength do
            bases[e.start + k - 1] = e.ir:sub(k, k)
            bases[e.stop - e.irLength + k] = right:sub(k, k)
        end
    end
    table.sort(elements, byPosition)
    return table.concat(bases), elements
end

local function maximal(s, e)
    local k = e.irLength
    if e.start > 1 and e.stop < #s and pairs_(s, e.start - 1, e.stop + 1) then return false end
    return not (e.length - 2 * (k + 1) >= M.MIN_GAP and pairs_(s, e.start + k, e.stop - k))
end

function M.generate()
    while true do
        local s, elements = build()
        local clean = true
        for _, e in ipairs(elements) do clean = clean and maximal(s, e) end
        if clean then return s, elements end
    end
end

function M.detect(s)
    local k, index, found, seen = M.IR_MIN, {}, {}, {}
    for i = 1, #s - k + 1 do
        local kmer = s:sub(i, i + k - 1)
        index[kmer] = index[kmer] or {}
        table.insert(index[kmer], i)
    end

    for i = 1, #s - k + 1 do
        for _, j in ipairs(index[reverseComplement(s:sub(i, i + k - 1))] or {}) do
            if j - (i + k) >= M.MIN_GAP then
                local start, stop = i, j + k - 1
                while start > 1 and stop < #s and pairs_(s, start - 1, stop + 1) do
                    start, stop = start - 1, stop + 1
                end
                local key = start .. ":" .. stop
                if not seen[key] then
                    seen[key] = true
                    local ir = i - start + k
                    while stop - start + 1 - 2 * (ir + 1) >= M.MIN_GAP and pairs_(s, start + ir, stop - ir) do
                        ir = ir + 1
                    end
                    found[#found + 1] = { start = start, stop = stop, length = stop - start + 1, irLength = ir, ir = s:sub(start, start + ir - 1) }
                end
            end
        end
    end
    table.sort(found, byPosition)
    return found
end

function M.arrange(elements)
    for i, a in ipairs(elements) do
        local parts = {}
        for j, b in ipairs(elements) do
            if i ~= j then
                if b.start <= a.start and a.stop <= b.stop then
                    parts[#parts + 1] = "inside #" .. j
                elseif a.start <= b.start and b.stop <= a.stop then
                    parts[#parts + 1] = "contains #" .. j
                elseif b.start <= a.stop and a.start <= b.stop then
                    parts[#parts + 1] = "overlaps #" .. j
                end
            end
        end
        a.arrangement = #parts > 0 and table.concat(parts, ", ") or "separate"
    end
end

function M.compare(planted, found)
    for _, p in ipairs(planted) do
        for _, e in ipairs(found) do
            if e.start == p.start and e.stop == p.stop then
                e.case, p.found = p.case, true
            end
        end
    end
end

if name == "Exercise2" then return M end

local sequence, planted = M.generate()
local found = M.detect(sequence)
M.arrange(planted)
M.arrange(found)
M.compare(planted, found)

print("Synthetic sequence (" .. #sequence .. " bp):")
for i = 1, #sequence, 60 do
    local groups = {}
    for g = i, math.min(i + 59, #sequence), 10 do groups[#groups + 1] = sequence:sub(g, g + 9) end
    print(string.format("%6d %s", i, table.concat(groups, " ")))
end

print()
print("Planted elements (expected output)")
print(" #  Start   End  Length  IR  Inverted repeat   Case")
for i, e in ipairs(planted) do
    print(string.format("%2d  %5d %5d  %6d  %2d  %-16s  %s", i, e.start, e.stop, e.length, e.irLength, e.ir, e.case))
end

print()
print("Detected elements")
print(" #  Start   End  Length  IR  Inverted repeat   Arrangement")
local exact = 0
for i, e in ipairs(found) do
    if e.case then exact = exact + 1 end
    print(string.format("%2d  %5d %5d  %6d  %2d  %-16s  %s%s", i, e.start, e.stop, e.length, e.irLength, e.ir,
        e.arrangement, e.case and "" or "  (not planted)"))
end

print()
print(string.format("Recovered exactly: %d of %d planted elements, %d not planted", exact, #planted, #found - exact))
