local name = ...

local M = { S1 = "ACCGTGAAGCCAATAC", S2 = "AGCGTGCAGCCAATAC", MATCH = 1, MISMATCH = -1, GAP = -1 }

function M.align(a, b, match, mismatch, gap)
    match, mismatch, gap = match or M.MATCH, mismatch or M.MISMATCH, gap or M.GAP
    local n, m = #a, #b
    local F, dirs = {}, {}
    for i = 0, n do
        F[i], dirs[i] = {}, {}
        for j = 0, m do
            if i == 0 or j == 0 then
                F[i][j] = (i + j) * gap
                dirs[i][j] = { up = i > 0, left = j > 0 }
            else
                local s = a:sub(i, i) == b:sub(j, j) and match or mismatch
                local diag, up, left = F[i - 1][j - 1] + s, F[i - 1][j] + gap, F[i][j - 1] + gap
                local best = math.max(diag, up, left)
                F[i][j] = best
                dirs[i][j] = { diag = diag == best, up = up == best, left = left == best, s = s }
            end
        end
    end

    local steps, i, j = {}, n, m
    while i > 0 or j > 0 do
        local d = dirs[i][j]
        table.insert(steps, 1, { i, j })
        if d.diag then
            i, j = i - 1, j - 1
        elseif d.up then
            i = i - 1
        else
            j = j - 1
        end
    end

    local path, onPath = { [0] = { 0, 0 } }, { [0] = 0 }
    local top, middle, bottom, matches, mismatches, gaps = {}, {}, {}, 0, 0, 0
    for k, cell in ipairs(steps) do
        local previous = k == 1 and path[0] or steps[k - 1]
        path[k], onPath[cell[1] * (m + 1) + cell[2]] = cell, k
        local x = cell[1] > previous[1] and a:sub(cell[1], cell[1]) or "-"
        local y = cell[2] > previous[2] and b:sub(cell[2], cell[2]) or "-"
        local mark = " "
        if x == "-" or y == "-" then
            gaps = gaps + 1
        elseif x == y then
            mark, matches = "|", matches + 1
        else
            mark, mismatches = ".", mismatches + 1
        end
        top[k], middle[k], bottom[k] = x, mark, y
    end

    return {
        a = a, b = b, F = F, dirs = dirs, path = path, onPath = onPath,
        top = table.concat(top), middle = table.concat(middle), bottom = table.concat(bottom),
        matches = matches, mismatches = mismatches, gaps = gaps, length = #steps, score = F[n][m],
        match = match, mismatch = mismatch, gap = gap,
    }
end

if name == "Exercise1" then return M end

local a, b = (arg[1] or M.S1):upper(), (arg[2] or M.S2):upper()
local r = M.align(a, b, tonumber(arg[3]), tonumber(arg[4]), tonumber(arg[5]))

print(string.format("S1 = %s (%d nt)", a, #a))
print(string.format("S2 = %s (%d nt)", b, #b))
print(string.format("Scoring: match %+g, mismatch %+g, gap %+g", r.match, r.mismatch, r.gap))
print()
print("Score matrix F (* = traceback path)")
local header = { "      -" }
for j = 1, #b do header[#header + 1] = string.format("%5s", b:sub(j, j)) end
print(table.concat(header))
for i = 0, #a do
    local row = { i == 0 and " -" or " " .. a:sub(i, i) }
    for j = 0, #b do
        row[#row + 1] = string.format("%4g%s", r.F[i][j], r.onPath[i * (#b + 1) + j] and "*" or " ")
    end
    print(table.concat(row))
end

print()
print("Alignment")
print("S1  " .. r.top)
print("    " .. r.middle)
print("S2  " .. r.bottom)
print()
local function share(count) return string.format("%d/%d (%.1f%%)", count, r.length, r.length > 0 and count / r.length * 100 or 0) end
print("Length:     " .. r.length)
print("Identity:   " .. share(r.matches))
print("Mismatches: " .. share(r.mismatches))
print("Gaps:       " .. share(r.gaps))
print("Score:      " .. r.score)
