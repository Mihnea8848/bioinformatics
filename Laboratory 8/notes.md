# Laboratory 8

### Exercise 1
DNA Motif PWM Genome Scanner

Build a DNA motif scanner that takes a target genome sequence (from a FASTA file) and a set of equal-length example motif sequences, builds a Position Weight Matrix (PWM) with log-likelihoods, and scans the entire genome using a sliding window to plot the signal scores alongside the DNA sequence.

1. Inputs:
   - Load a target FASTA file (or enter/paste a DNA sequence).
   - Provide a set of example motif sequences of equal length W (e.g., 11 bp from class/whiteboard, or a randomize option such as 10 random sequences of length 10).
2. Matrices construction (for each position 1..W and base A, C, G, T):
   - Count matrix: count how many times each nucleotide appears at each position. If a count is 0, replace it with a small pseudocount (e.g., 1e-6) to avoid 0 in logarithms.
   - Relative frequency matrix: Freq(b, j) = Count(b, j) / N
   - Log-likelihood matrix, relative to uniform background (0.25): Score(b, j) = ln(Freq(b, j) / 0.25)
3. Sliding-window genome scan:
   - Slide a window of length W across the target genome one base at a time (step = 1).
   - For each window S_i, sum the log-likelihood score of each base at its position j in the window.
4. Visualization and output:
   - Plot the window scores as a signal chart aligned with the DNA sequence track underneath (with zooming/panning and highlighting of hits above a threshold).
   - Display the count, relative frequency and log-likelihood matrices, the target sequence letter frequencies (A, C, G, T counts and percentages), and motif set vs background frequency logos.
