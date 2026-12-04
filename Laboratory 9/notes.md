# Laboratory 9

### Exercise 1
Two sequences, one for each model:

S1="ATCGATTCGATATCATACACGTAT"
S2="CTCGACTAGTATGAAGTCCACGCTTG"

For each model compute the transition matrix, taking into consideration the transition between letters, with rows and columns as from/to, showing the probability:

Tr = count(XY) / count(X), e.g. Tr(AC) = count(AC) / count(A)

Integrate the 2 matrices into 1 logarithmic matrix:

LLM = log2(observed / expected) = log2(M1 / M2)
