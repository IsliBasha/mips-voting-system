# Voting System Simulator in MIPS Assembly

> A complete academic project demonstrating low-level systems programming using MIPS Assembly language, designed to run in the **MARS MIPS Simulator**.

## Sample Output (MARS Console)

```
============================================================
  +----------------------------------------------------------+
  |     ELECTRONIC VOTING SYSTEM SIMULATOR  v1.0            |
  |        MIPS Assembly  |  MARS Simulator v4.5+           |
  +----------------------------------------------------------+
============================================================
  [1] Cast Your Vote          [5] Reset Election
  [2] View Election Results   [6] MMIO Terminal Simulation
  [3] View Statistics         [7] Live Update Simulation
  [4] Declare Winner          [0] Exit System
============================================================

  >> Enter choice: 2

  [ ELECTION RESULTS ]
============================================================
  Candidate : Alice Johnson   Votes: 2   Chart: ##
  Candidate : Bob Smith       Votes: 0   Chart:
  Candidate : Carol Williams  Votes: 1   Chart: #
  Candidate : David Brown     Votes: 0   Chart:
  Candidate : Eva Martinez    Votes: 0   Chart:

  >> TOTAL VOTES CAST: 3 votes

  [ WINNER DECLARATION ]
  *** WINNER: Alice Johnson ***
  With: 2 votes
============================================================
```

---

## Project Title

**Electronic Voting System Simulator v1.0**  
*MIPS Assembly Language Project — Computer Organization Course*

---

## Objectives

1. Demonstrate fundamental MIPS Assembly programming concepts in a realistic context
2. Implement array-based data structures using MIPS memory addressing
3. Build modular programs using procedures and the MIPS calling convention
4. Simulate Memory-Mapped I/O (MMIO) device interaction
5. Model interrupt-driven behaviour through software timer simulation
6. Apply MIPS stack discipline (save/restore `$ra` and `$s` registers)

---

## Features

| Feature | Description |
|---|---|
| **Cast Vote** | Interactive menu to select a candidate; validates input; increments vote array |
| **View Results** | Displays all candidates with vote counts and ASCII bar charts |
| **Statistics** | Single-pass O(n) algorithm for max, min, average, leading candidate, vote % |
| **Winner Declaration** | Two-phase algorithm with full tie-detection and listing |
| **Reset Election** | Explicit array-zeroing loop with progress display; resets all MMIO registers |
| **MMIO Simulation** | Step-by-step walk-through of Control/Data/Status register writes |
| **Live Update** | Software timer loop triggering periodic display refreshes (ISR model) |

---

## Technologies Used

| Technology | Version | Role |
|---|---|---|
| MIPS Assembly | MIPS32 ISA | Implementation language |
| MARS Simulator | v4.5+ | Assembler, simulator, debugger |
| Java (runtime) | JDK 8+ | Required to run MARS |

---

## MARS Setup Instructions

### Step 1 — Install Java
MARS requires Java 8 or later.

```bash
java -version    # Should output: java version "1.8.x" or later
```

### Step 2 — Download MARS
Download `Mars4_5.jar` from Missouri State University:  
[http://courses.missouristate.edu/kenvollmar/mars/](http://courses.missouristate.edu/kenvollmar/mars/)

### Step 3 — Launch MARS
```bash
java -jar Mars4_5.jar
```

---

## How to Run the Project

1. Launch MARS
2. **File → Open** → select `voting_system.asm`
3. Press **F3** to Assemble
4. Press **F5** to Run
5. Type input in the **Run I/O** console at the bottom
6. To restart: **F12** (Reset) then **F5**

### Useful Shortcuts

| Key | Action |
|---|---|
| F3 | Assemble |
| F5 | Run |
| F7 | Step one instruction |
| F8 | Step one statement |
| F12 | Reset |

---

## Program Structure

```
voting_system.asm
├── .data segment
│   ├── Candidate names (5 strings)
│   ├── cand_names[]   — pointer array (5 words)
│   ├── vote_counts[]  — integer array (5 words, init 0)
│   ├── MMIO simulation registers (4 words)
│   ├── Timer variables (2 words)
│   └── UI messages (all strings)
│
└── .text segment
    ├── main                 — dispatch loop
    ├── displayMenu          — menu renderer + input reader
    ├── castVote             — vote input + validation + array update
    ├── displayResults       — iterate + bar chart display
    ├── calculateStatistics  — O(n) max/min/avg/pct computation
    ├── findWinner           — two-phase winner + tie detection
    ├── resetElection        — array zeroing loop + MMIO reset
    ├── simulateTerminal     — MMIO register write walk-through
    └── liveUpdate           — timer loop + modulo-triggered refresh
```

---

## Module Explanations

### `castVote`
Validates input (1–5) then increments `vote_counts[choice-1]` via base+offset addressing.

### `calculateStatistics`
Single O(n) pass computing max, min, sum. Uses MIPS `div` instruction for average.

### `findWinner`
Phase 1 finds maximum. Phase 2 counts candidates at that maximum (tie detection).

### `resetElection`
Loops `i = 0..4` storing `$zero` to each `vote_counts[i]` — the assembly memset pattern.

### `simulateTerminal`
Demonstrates the 3-register MMIO protocol: Control → Data → Status.

### `liveUpdate`
Timer loop using `div`/`mfhi` for modulo check to trigger periodic display refreshes.

---

## Screenshots (Placeholders)

> Capture in MARS Run I/O console.

1. `screenshot_01_menu.png` — Main menu
2. `screenshot_02_vote.png` — Vote casting
3. `screenshot_03_results.png` — Results + bar chart
4. `screenshot_04_stats.png` — Statistics output
5. `screenshot_05_winner.png` — Winner declaration
6. `screenshot_06_tie.png` — Tie scenario
7. `screenshot_07_reset.png` — Reset with progress
8. `screenshot_08_mmio.png` — MMIO terminal walk-through
9. `screenshot_09_live.png` — Live update ticks

---

## Future Improvements

- Dynamic candidate registration at runtime
- Voter ID validation (prevent double voting)
- File export using MARS file I/O syscalls (13–16)
- Graphical output via MARS Bitmap Display tool
- Real MMIO using MARS Keyboard and Display tool
- Date/time stamping with real-time clock simulation

---

## File Index

| File | Description |
|---|---|
| `voting_system.asm` | Complete MIPS Assembly source (all 9 modules) |
| `README.md` | Setup, usage, and structure guide |
| `EXPLANATION.md` | Technical deep-dive into each module |
| `PRESENTATION.md` | 10-section presentation outline |
| `SYSTEM_FLOW.md` | ASCII flow diagrams |
| `MEMORY_LAYOUT.md` | Data segment and stack frame diagrams |
| `WALKTHROUGH.md` | Sample execution with expected output |
| `TESTING.md` | Test scenarios and expected results |
| `CHALLENGES.md` | Challenges and solutions |
