# Bioinformatics

Laboratories from the Bioinformatics class at FILS, 4th year, written mostly in Lua.

All labs can be tried in the browser: **https://mihnea8848.github.io/bioinformatics/**

| Lab | Topic |
| --- | --- |
| 1 | Nucleotide frequencies |
| 2 | Translation |
| 3 | Codon frequencies |
| 4 | Genome reassembly |
| 5 | Transposable elements |
| 6 | Restriction digest and transposons |
| 7 | Needleman-Wunsch alignment |
| 8 | PWM genome scanner |
| 9 | Markov chain log-likelihood |

Each folder has a `notes.md` with the exercise statement.

## Running locally

Labs 1–5 are terminal scripts:

```sh
cd "Laboratory 3"
lua Exercise1.lua [file.fna]
```

Labs 6–9 are [LÖVE](https://love2d.org) 11 apps:

```sh
love "Laboratory 8"
```

The web page is built by `web/build.sh` (love.js and wasmoon) and deployed with GitHub Actions.
