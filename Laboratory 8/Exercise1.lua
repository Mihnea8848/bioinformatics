local name = ...

local M = {
    MOTIFS = {
        "GAGGTAAAC", "TCCGTAAGT", "CAGGTTGGA", "ACAGTCAGT", "TAGGTCATT",
        "TAGGTACTG", "ATGGTAACT", "CAGGTATAC", "TGTGTGAGT", "AAGGTAAGT",
    },
    PSEUDOCOUNT = 1e-6,
    BACKGROUND = 0.25,
    BASES = { "A", "C", "G", "T" },
}
local INDEX = { A = 1, C = 2, G = 3, T = 4 }
M.INDEX = INDEX

function M.clean(s)
    return (s:upper():gsub("[^ACGT]", ""))
end

function M.matrices(motifs)
    local n, width = #motifs, #motifs[1]
    local counts, freq, score = {}, {}, {}
    for b = 1, 4 do counts[b], freq[b], score[b] = {}, {}, {} end
    for j = 1, width do
        for b = 1, 4 do counts[b][j] = 0 end
        for _, motif in ipairs(motifs) do
            local b = INDEX[motif:sub(j, j)]
            counts[b][j] = counts[b][j] + 1
        end
        for b = 1, 4 do
            if counts[b][j] == 0 then counts[b][j] = M.PSEUDOCOUNT end
            freq[b][j] = counts[b][j] / n
            score[b][j] = math.log(freq[b][j] / M.BACKGROUND)
        end
    end
    return { n = n, width = width, counts = counts, freq = freq, score = score }
end

function M.scan(target, score, width)
    local scores = {}
    for i = 1, #target - width + 1 do
        local s = 0
        for j = 1, width do
            local b = INDEX[target:sub(i + j - 1, i + j - 1)]
            s = s + score[b][j]
        end
        scores[i] = s
    end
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
local title, target
local file = io.open(source)
if file then
    file:close()
    title, target = M.readFasta(source)
else
    title, target = "Sequence", M.clean(source)
end

local pwm = M.matrices(M.MOTIFS)

print(string.format("Motifs: N = %d, W = %d", pwm.n, pwm.width))
for i, motif in ipairs(M.MOTIFS) do print(string.format("%3d  %s", i, motif)) end
print()

local function matrix(label, rows, format)
    print(label)
    local header = {}
    for j = 1, pwm.width do header[j] = string.format("%8d", j) end
    print("   " .. table.concat(header, " "))
    for b, base in ipairs(M.BASES) do
        local cells = {}
        for j = 1, pwm.width do cells[j] = string.format(format, rows[b][j]) end
        print(base .. "  " .. table.concat(cells, " "))
    end
    print()
end

matrix("Count matrix", pwm.counts, "%8.6g")
matrix("Relative frequency matrix", pwm.freq, "%8.3g")
matrix("Log-likelihood matrix ln(freq / 0.25)", pwm.score, "%8.3f")

local scores = M.scan(target, pwm.score, pwm.width)
local counts = M.frequencies(target)
print(string.format("Target: %s (%d nt)", title, #target))
for b, base in ipairs(M.BASES) do
    print(string.format("  %s  %6d  %6.2f%%", base, counts[b], counts[b] / math.max(#target, 1) * 100))
end
print(string.format("Windows scanned: %d", #scores))
print()

local order = {}
for i = 1, #scores do order[i] = i end
table.sort(order, function(a, b) return scores[a] > scores[b] end)
print("Top windows")
print(" Start  Window      Score")
for k = 1, math.min(#order, 20) do
    local i = order[k]
    print(string.format("%6d  %s  %8.3f", i, target:sub(i, i + pwm.width - 1), scores[i]))
end
