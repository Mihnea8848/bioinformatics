local name = ...

local M = {
    S1 = "ATCGATTCGATATCATACACGTAT",
    S2 = "CTCGACTAGTATGAAGTCCACGCTTG",
    WINDOW = 9,
    BASES = { "A", "C", "G", "T" },
}
local INDEX = { A = 1, C = 2, G = 3, T = 4 }
M.INDEX = INDEX

function M.clean(s)
    return (s:upper():gsub("[^ACGT]", ""))
end

function M.model(s)
    local nucleotides, pairs_, transitions = { 0, 0, 0, 0 }, {}, {}
    for i = 1, 4 do pairs_[i] = { 0, 0, 0, 0 } end
    for i = 1, #s do
        local a = INDEX[s:sub(i, i)]
        nucleotides[a] = nucleotides[a] + 1
        if i < #s then
            local b = INDEX[s:sub(i + 1, i + 1)]
            pairs_[a][b] = pairs_[a][b] + 1
        end
    end
    for i = 1, 4 do
        transitions[i] = {}
        for j = 1, 4 do transitions[i][j] = pairs_[i][j] / math.max(nucleotides[i], 1) end
    end
    return { sequence = s, nucleotides = nucleotides, pairs = pairs_, transitions = transitions }
end

function M.llm(plus, minus)
    local L = {}
    for i = 1, 4 do
        L[i] = {}
        for j = 1, 4 do
            local p, q = plus.transitions[i][j], minus.transitions[i][j]
            L[i][j] = (p > 0 and q > 0) and math.log(p / q) / math.log(2) or 0
        end
    end
    return L
end

function M.scan(target, L, window)
    local n, steps, prefix = #target, {}, { [0] = 0 }
    for k = 1, n - 1 do
        local a, b = INDEX[target:sub(k, k)], INDEX[target:sub(k + 1, k + 1)]
        steps[k] = (a and b) and L[a][b] or 0
        prefix[k] = prefix[k - 1] + steps[k]
    end
    local scores = {}
    for i = 1, n - window + 1 do scores[i] = prefix[i + window - 2] - prefix[i - 1] end
    return scores
end

function M.frequencies(s)
    local counts = { 0, 0, 0, 0 }
    for i = 1, #s do
        local k = INDEX[s:sub(i, i)]
        if k then counts[k] = counts[k] + 1 end
    end
    return counts
end

function M.readFasta(path, lines)
    local title, parts = nil, {}
    for raw in (lines or io.lines)(path) do
        local line = raw:gsub("\r", "")
        if line:sub(1, 1) == ">" then
            title = title or line:sub(2)
        else
            parts[#parts + 1] = line
        end
    end
    return title or path:match("[^/]+$"), M.clean(table.concat(parts))
end

if name == "Exercise1" then return M end

local directory = arg[0]:match("^(.*)/") or "."
local source = arg[1] or directory .. "/../Laboratory 3/GCF_002194405.1_ViralProj390412_genomic.fna"
local window = tonumber(arg[2]) or M.WINDOW
local title, target
local file = io.open(source)
if file then
    file:close()
    title, target = M.readFasta(source)
else
    title, target = "Sequence", M.clean(source)
end

local plus, minus = M.model(M.S1), M.model(M.S2)
local L = M.llm(plus, minus)

local function matrix(label, rows, format)
    print(label)
    print("from\\to        A        C        G        T")
    for i, base in ipairs(M.BASES) do
        local cells = {}
        for j = 1, 4 do cells[j] = string.format(format, rows[i][j]) end
        print(string.format("   %s    %s", base, table.concat(cells, " ")))
    end
    print()
end

for _, m in ipairs({ { "M1 (+)", plus }, { "M2 (-)", minus } }) do
    local model = m[2]
    print(string.format("%s = %s (%d nt)   A %d  C %d  G %d  T %d", m[1], model.sequence, #model.sequence,
        model.nucleotides[1], model.nucleotides[2], model.nucleotides[3], model.nucleotides[4]))
    matrix("Dinucleotide counts", model.pairs, "%8d")
    matrix("Transition probabilities Tr = count(XY) / count(X)", model.transitions, "%8.3f")
end
matrix("Log-likelihood matrix LLM = log2(M1 / M2)", L, "%8.3f")

local scores = M.scan(target, L, window)
local counts = M.frequencies(target)
print(string.format("Target: %s (%d nt)   A %d  C %d  G %d  T %d", title, #target, counts[1], counts[2], counts[3], counts[4]))
print(string.format("Window: %d   Windows scanned: %d", window, #scores))
print()

local order = {}
for i = 1, #scores do order[i] = i end
if #scores > 30 then table.sort(order, function(a, b) return scores[a] > scores[b] end) end
print(#scores > 30 and "Top windows" or "Windows")
print(" Start  Window      Score")
for k = 1, math.min(#order, 30) do
    local i = order[k]
    print(string.format("%6d  %s  %8.3f", i, target:sub(i, i + window - 1), scores[i]))
end
