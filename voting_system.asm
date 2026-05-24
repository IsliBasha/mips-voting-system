# =====================================================================
# VOTING SYSTEM SIMULATOR IN MIPS ASSEMBLY
# =====================================================================
# Project:    Electronic Voting System Simulator
# Simulator:  MARS MIPS Simulator v4.5+
# Language:   MIPS Assembly (32-bit)
# Author:     [Student Name]
# Course:     Computer Organization / Assembly Language Programming
# =====================================================================
#
# HOW TO RUN IN MARS:
#   1. Open MARS Simulator
#   2. File -> Open -> select voting_system.asm
#   3. Press F3 to Assemble
#   4. Press F5 to Run
#   5. Interact via the Run I/O console at the bottom
#
# REGISTER CONVENTIONS USED:
#   $zero ($0)  - Constant zero (always reads as 0)
#   $t0-$t9     - Temporary registers (NOT preserved across calls)
#   $s0-$s7     - Saved registers (MUST be preserved across calls)
#   $a0-$a3     - Argument registers (passed to procedures)
#   $v0-$v1     - Return value registers
#   $sp         - Stack pointer (grows downward in memory)
#   $ra         - Return address (set by jal instruction)
#
# SYSCALL REFERENCE (MARS built-in services):
#   $v0 = 1  -> print_int    ($a0 = integer to print)
#   $v0 = 4  -> print_string ($a0 = address of null-terminated string)
#   $v0 = 5  -> read_int     (result returned in $v0)
#   $v0 = 10 -> exit         (terminate program)
#
# MEMORY LAYOUT:
#   .data segment  -> static data: strings, arrays, config variables
#   .text segment  -> program instructions (all procedures)
#   Stack          -> grows from high address downward ($sp decremented)
#
# MODULES IN THIS FILE:
#   1. main                 - Main loop dispatcher
#   2. displayMenu          - Renders menu, reads user choice
#   3. castVote             - Records one vote for a candidate
#   4. displayResults       - Shows all candidates + vote counts + bar
#   5. calculateStatistics  - Max/min/avg/top computation (O(n))
#   6. findWinner           - Winner declaration with tie handling
#   7. resetElection        - Zeroes all vote arrays (array write loop)
#   8. simulateTerminal     - MMIO voting terminal demonstration
#   9. liveUpdate           - Timer-based periodic refresh simulation
# =====================================================================

# =====================================================================
# DATA SEGMENT
# All static data: strings, arrays, configuration variables
# =====================================================================
    .data

# ---------------------------------------------------------------------
# SECTION 1: CANDIDATE DATA
# ---------------------------------------------------------------------
# Candidate names are stored as null-terminated ASCII strings.
# Each .asciiz directive allocates N+1 bytes in the data segment
# (N = string length + 1 null terminator byte).
# syscall 4 (print_string) stops printing when it reads the null byte.

    cand1_name:  .asciiz "Alice Johnson"
    cand2_name:  .asciiz "Bob Smith"
    cand3_name:  .asciiz "Carol Williams"
    cand4_name:  .asciiz "David Brown"
    cand5_name:  .asciiz "Eva Martinez"

# POINTER ARRAY TO CANDIDATE NAMES
# cand_names is an array of 5 words. Each word holds the ADDRESS
# of the corresponding name string (i.e., a pointer).
#
# Memory layout (each entry = 4 bytes):
#   cand_names + 0:  address of cand1_name  ("Alice Johnson\0")
#   cand_names + 4:  address of cand2_name  ("Bob Smith\0")
#   cand_names + 8:  address of cand3_name  ("Carol Williams\0")
#   cand_names + 12: address of cand4_name  ("David Brown\0")
#   cand_names + 16: address of cand5_name  ("Eva Martinez\0")
#
# To print name for candidate i:
#   la $t1, cand_names         <- base address of pointer array
#   sll $t2, $i, 2             <- byte offset = i * 4 (word size = 4)
#   add $t3, $t1, $t2          <- effective address of pointer
#   lw $a0, 0($t3)             <- dereference: load string address
#   li $v0, 4 / syscall        <- print the string

    .align 2
    cand_names:  .word cand1_name, cand2_name, cand3_name, cand4_name, cand5_name

# VOTE COUNTS ARRAY
# 5 words (4 bytes each), all initialized to zero.
# vote_counts[0] = votes for Alice, [1] = Bob, ..., [4] = Eva
#
# To read vote_counts[i]:
#   la $t1, vote_counts        <- base address
#   sll $t2, $i, 2             <- byte offset
#   add $t3, $t1, $t2          <- effective address
#   lw $t4, 0($t3)             <- load the count
#
# To increment vote_counts[i]:
#   ... (same as above to get address in $t3)
#   lw $t4, 0($t3)             <- load
#   addi $t4, $t4, 1           <- add 1
#   sw $t4, 0($t3)             <- store back

    .align 2
    vote_counts: .word 0, 0, 0, 0, 0

# Constants and global counters
    .align 2
    NUM_CANDS:   .word 5        # Total number of candidates (constant)
    .align 2
    total_votes: .word 0        # Running total of all valid votes cast

# ---------------------------------------------------------------------
# SECTION 2: MEMORY-MAPPED I/O (MMIO) SIMULATION
# ---------------------------------------------------------------------
# REAL MIPS MMIO Background:
#   In physical MIPS systems, I/O devices expose registers at fixed
#   memory addresses. Software reads and writes these addresses to
#   control hardware. No special I/O instructions are needed — the
#   memory bus routes these addresses to the device instead of RAM.
#
# MARS has REAL MMIO available under Tools -> Keyboard and Display
# MMIO Simulator at:
#   0xFFFF0000 = Receiver Control Register
#   0xFFFF0004 = Receiver Data Register
#   0xFFFF0008 = Transmitter Control Register
#   0xFFFF000C = Transmitter Data Register
#
# OUR CUSTOM VOTING TERMINAL MMIO SIMULATION:
# We define our own register map for 3 voting terminals:
#   mmio_ctrl_reg  (conceptual: 0xFFFF0000) -> write to activate
#   mmio_data_reg  (conceptual: 0xFFFF0004) -> write vote value
#   mmio_stat_reg  (conceptual: 0xFFFF0008) -> read terminal state
#
# Terminal Status Values:
#   0 = IDLE      (terminal powered off or not in use)
#   1 = WAITING   (ready, waiting for voter input)
#   2 = ACTIVE    (currently processing a vote)
#   3 = COMPLETE  (vote successfully committed to memory)

    .align 2
    mmio_ctrl_reg:    .word 0   # Control Register  (write to activate)
    .align 2
    mmio_data_reg:    .word 0   # Data Register     (holds vote value)
    .align 2
    mmio_stat_reg:    .word 0   # Status Register   (read-only in real HW)
    .align 2
    mmio_active_term: .word 0   # Active terminal ID (1, 2, or 3)

# States of 3 physical voting terminals: 0=idle, 1=waiting, 2=active
    .align 2
    terminal_states: .word 1, 1, 1   # All start WAITING

# ---------------------------------------------------------------------
# SECTION 3: TIMER SIMULATION DATA
# ---------------------------------------------------------------------
# In real embedded systems, a hardware timer generates periodic
# interrupts (e.g., every 10ms). The CPU handles these via an
# Interrupt Service Routine (ISR). We emulate this using a
# software loop + modulo check.

    .align 2
    timer_counter:   .word 0    # Current timer tick count
    .align 2
    update_interval: .word 3    # Trigger display refresh every N ticks

# ---------------------------------------------------------------------
# SECTION 4: ALL UI MESSAGES
# Separating strings from logic keeps code cleaner and more readable.
# In a real project these might be in a separate language file.
# ---------------------------------------------------------------------

# Layout separators
    sep_d:       .asciiz "============================================================\n"
    sep_s:       .asciiz "------------------------------------------------------------\n"
    newline:     .asciiz "\n"

# Main menu
    menu_hdr2:   .asciiz "  +----------------------------------------------------------+\n"
    menu_hdr3:   .asciiz "  |     ELECTRONIC VOTING SYSTEM SIMULATOR  v1.0            |\n"
    menu_hdr4:   .asciiz "  |        MIPS Assembly  |  MARS Simulator v4.5+           |\n"
    menu_hdr5:   .asciiz "  +----------------------------------------------------------+\n"
    menu_o1:     .asciiz "  [1] Cast Your Vote\n"
    menu_o2:     .asciiz "  [2] View Election Results\n"
    menu_o3:     .asciiz "  [3] View Statistics\n"
    menu_o4:     .asciiz "  [4] Declare Winner\n"
    menu_o5:     .asciiz "  [5] Reset Election\n"
    menu_o6:     .asciiz "  [6] MMIO Terminal Simulation\n"
    menu_o7:     .asciiz "  [7] Live Update Simulation\n"
    menu_o0:     .asciiz "  [0] Exit System\n"
    menu_prompt: .asciiz "\n  >> Enter choice: "
    menu_bad:    .asciiz "  [!] Invalid choice. Please enter 0-7.\n"

# Cast vote
    cv_hdr:      .asciiz "\n  [ CAST YOUR VOTE ]\n"
    cv_list:     .asciiz "  Candidates:\n"
    cv_lbr:      .asciiz "  ["
    cv_rbr:      .asciiz "] "
    cv_prompt:   .asciiz "\n  >> Enter candidate number (1-5): "
    cv_ok_pre:   .asciiz "\n  [OK] Vote recorded for: "
    cv_ok_post:  .asciiz "\n"
    cv_err:      .asciiz "  [!] Invalid candidate. Choose 1-5.\n"

# Display results
    dr_hdr:      .asciiz "\n  [ ELECTION RESULTS ]\n"
    dr_name:     .asciiz "  Candidate : "
    dr_votes:    .asciiz "  Votes     : "
    dr_bar:      .asciiz "  Chart     : "
    dr_total:    .asciiz "\n  >> TOTAL VOTES CAST: "
    bar_sym:     .asciiz "#"
    votes_sfx:   .asciiz " votes\n"

# Statistics
    st_hdr:      .asciiz "\n  [ ELECTION STATISTICS ]\n"
    st_cands:    .asciiz "  Candidates       : 5\n"
    st_total:    .asciiz "  Total Votes      : "
    st_high:     .asciiz "  Highest Votes    : "
    st_low:      .asciiz "  Lowest Votes     : "
    st_avg:      .asciiz "  Average Votes    : "
    st_top:      .asciiz "  Leading Candidate: "
    st_pct_pre:  .asciiz "  Top Vote Share   : "
    st_pct_post: .asciiz "%\n"

# Winner
    wn_hdr:      .asciiz "\n  [ WINNER DECLARATION ]\n"
    wn_star:     .asciiz "  *** WINNER: "
    wn_with:     .asciiz " ***\n  With: "
    wn_novotes:  .asciiz "  [!] No votes have been cast yet.\n"
    wn_tie_pre:  .asciiz "\n  *** TIE! Multiple candidates share "
    wn_tie_post: .asciiz " votes ***\n"
    wn_tied:     .asciiz "  Tied -> "

# Reset
    rs_hdr:      .asciiz "\n  [ RESET ELECTION ]\n"
    rs_warn:     .asciiz "  WARNING: This will permanently erase all vote data!\n"
    rs_confirm:  .asciiz "  Confirm reset? (1=Yes, 0=No): "
    rs_clearing: .asciiz "  Clearing index ["
    rs_cleared:  .asciiz "] -> 0\n"
    rs_done:     .asciiz "\n  [RESET COMPLETE] All data cleared. Election reset.\n"
    rs_cancel:   .asciiz "  [CANCELLED] Reset aborted. Data preserved.\n"

# MMIO simulation
    mm_hdr:      .asciiz "\n  [ MMIO TERMINAL SIMULATION ]\n"
    mm_intro:    .asciiz "  Demonstrating Memory-Mapped I/O for voting terminals.\n"
    mm_map_hdr:  .asciiz "  MMIO Register Map (simulated):\n"
    mm_map1:     .asciiz "    0xFFFF0000 -> Control Register  (Write: activate terminal)\n"
    mm_map2:     .asciiz "    0xFFFF0004 -> Data Register     (Write: vote value 1-5)\n"
    mm_map3:     .asciiz "    0xFFFF0008 -> Status Register   (Read: 0=idle 2=active 3=done)\n"
    mm_sel:      .asciiz "  Select Terminal ID (1-3): "
    mm_act1:     .asciiz "  [MMIO] Writing 0x01 to Control Register (0xFFFF0000)...\n"
    mm_act2:     .asciiz "  [MMIO] Terminal "
    mm_act3:     .asciiz " -> STATUS: ACTIVE\n"
    mm_vote_q:   .asciiz "  [MMIO] Enter vote for this terminal (1-5): "
    mm_dreg:     .asciiz "  [MMIO] Writing vote value to Data Register (0xFFFF0004)...\n"
    mm_commit:   .asciiz "  [MMIO] Status Register (0xFFFF0008) -> COMPLETE. Vote committed.\n"
    mm_done1:    .asciiz "  [MMIO] Terminal "
    mm_done2:    .asciiz " -> STATUS: COMPLETE\n"
    mm_invalid:  .asciiz "  [!] Invalid terminal ID. Choose 1-3.\n"
    mm_inv_vote: .asciiz "  [!] Invalid vote value. Must be 1-5.\n"

# Live update / timer
    lu_hdr:      .asciiz "\n  [ LIVE UPDATE SIMULATION ]\n"
    lu_intro:    .asciiz "  Simulating a hardware timer triggering periodic display refreshes.\n"
    lu_concept:  .asciiz "  (Real HW: timer ISR fires every N milliseconds automatically)\n"
    lu_rounds:   .asciiz "  Simulation rounds to run (1-10): "
    lu_tick:     .asciiz "  [TICK] Timer counter = "
    lu_refresh:  .asciiz "  [ISR]  Timer interrupt fired -> refreshing election display...\n"
    lu_fin:      .asciiz "\n  [DONE] Live simulation complete.\n"

# Exit
    exit_msg:    .asciiz "\n  Goodbye! Thank you for using the MIPS Voting System.\n"

# =====================================================================
# TEXT SEGMENT — All executable code
# =====================================================================
    .text
    .globl main

# =====================================================================
# PROCEDURE: main
# Entry point of the program. Runs an infinite dispatch loop.
# Each iteration: call displayMenu -> branch on returned choice.
#
# DESIGN PATTERN: Central dispatcher
#   This is a common pattern for menu-driven programs in assembly.
#   One jal to displayMenu, then a cascade of beq/bne branches.
#
# Stack: No allocation needed here (we do not call two levels deep
#        from main itself — each sub-call returns before next starts).
# =====================================================================
main:
    # ------------------------------------------------------------------
    # MAIN DISPATCH LOOP — runs until user enters 0
    # ------------------------------------------------------------------
main_loop:
    jal  displayMenu            # Get choice; result returned in $v0
    move $t0, $v0               # Save before any syscall overwrites $v0

    beq  $t0, $zero, main_exit  # 0 -> exit

    li   $t1, 1
    beq  $t0, $t1, main_vote    # 1 -> cast vote
    li   $t1, 2
    beq  $t0, $t1, main_results # 2 -> results
    li   $t1, 3
    beq  $t0, $t1, main_stats   # 3 -> statistics
    li   $t1, 4
    beq  $t0, $t1, main_winner  # 4 -> winner
    li   $t1, 5
    beq  $t0, $t1, main_reset   # 5 -> reset
    li   $t1, 6
    beq  $t0, $t1, main_mmio    # 6 -> MMIO simulation
    li   $t1, 7
    beq  $t0, $t1, main_live    # 7 -> live update

    # Invalid input — print error, loop again
    la   $a0, menu_bad
    li   $v0, 4
    syscall
    j    main_loop

main_vote:
    jal  castVote
    j    main_loop

main_results:
    jal  displayResults
    j    main_loop

main_stats:
    jal  calculateStatistics
    j    main_loop

main_winner:
    jal  findWinner
    j    main_loop

main_reset:
    jal  resetElection
    j    main_loop

main_mmio:
    jal  simulateTerminal
    j    main_loop

main_live:
    jal  liveUpdate
    j    main_loop

main_exit:
    la   $a0, exit_msg
    li   $v0, 4
    syscall
    li   $v0, 10                # syscall 10 = exit program
    syscall

# =====================================================================
# PROCEDURE: displayMenu
# Description: Prints the main menu banner and reads user's integer
#              choice from the console.
#
# Parameters:  None
# Returns:     $v0 = integer entered by user
# Stack frame: 4 bytes — saves $ra (good habit even without sub-calls)
# =====================================================================
displayMenu:
    addi $sp, $sp, -4
    sw   $ra, 0($sp)

    la   $a0, sep_d
    li   $v0, 4
    syscall
    la   $a0, menu_hdr2
    li   $v0, 4
    syscall
    la   $a0, menu_hdr3
    li   $v0, 4
    syscall
    la   $a0, menu_hdr4
    li   $v0, 4
    syscall
    la   $a0, menu_hdr5
    li   $v0, 4
    syscall
    la   $a0, sep_d
    li   $v0, 4
    syscall

    la   $a0, menu_o1
    li   $v0, 4
    syscall
    la   $a0, menu_o2
    li   $v0, 4
    syscall
    la   $a0, menu_o3
    li   $v0, 4
    syscall
    la   $a0, menu_o4
    li   $v0, 4
    syscall
    la   $a0, menu_o5
    li   $v0, 4
    syscall
    la   $a0, menu_o6
    li   $v0, 4
    syscall
    la   $a0, menu_o7
    li   $v0, 4
    syscall
    la   $a0, menu_o0
    li   $v0, 4
    syscall
    la   $a0, sep_d
    li   $v0, 4
    syscall

    la   $a0, menu_prompt
    li   $v0, 4
    syscall
    li   $v0, 5                 # syscall 5 = read integer from console
    syscall
    # $v0 now contains user's input integer

    lw   $ra, 0($sp)
    addi $sp, $sp, 4
    jr   $ra                    # Return; $v0 = user's menu choice

# =====================================================================
# PROCEDURE: castVote
# Description: Shows candidate list, reads vote, validates, increments
#              vote_counts[] and total_votes.
#
# KEY CONCEPT — Array of Pointers:
#   cand_names is NOT an array of strings.
#   It is an array of POINTERS (addresses) that point to strings.
#   Accessing name[i] requires TWO memory reads:
#     1. Load the pointer:  lw $a0, cand_names + (i*4)
#     2. Use it as address: syscall 4 dereferences $a0 to print
#
# KEY CONCEPT — Array Indexing:
#   MIPS words are 4 bytes. To index element i:
#     byte_offset = i * 4 = i << 2  (shift left by 2)
#   sll $t, $i, 2  is cheaper than mul and produces correct offset.
#
# Stack frame: 8 bytes ($ra at offset 4, $s0 at offset 0)
# $s0 used as loop counter (callee-saved, must survive sub-calls)
# =====================================================================
castVote:
    addi $sp, $sp, -8
    sw   $ra, 4($sp)
    sw   $s0, 0($sp)

    la   $a0, sep_d
    li   $v0, 4
    syscall
    la   $a0, cv_hdr
    li   $v0, 4
    syscall
    la   $a0, cv_list
    li   $v0, 4
    syscall

    # ------------------------------------------------------------------
    # LOOP: Display all candidates with their 1-based number
    # for (i = 0; i < NUM_CANDS; i++)
    # ------------------------------------------------------------------
    li   $s0, 0                 # i = 0

cv_display_loop:
    lw   $t0, NUM_CANDS
    bge  $s0, $t0, cv_display_done   # exit when i >= 5

    # Print "  [" + (i+1) + "] " + candidate_name + newline
    la   $a0, cv_lbr
    li   $v0, 4
    syscall
    addi $a0, $s0, 1            # candidate number is 1-based: i+1
    li   $v0, 1                 # syscall 1 = print integer
    syscall
    la   $a0, cv_rbr
    li   $v0, 4
    syscall

    # Load and dereference pointer: cand_names[i] -> string address
    la   $t1, cand_names        # base address of pointer array
    sll  $t2, $s0, 2           # byte offset: i * 4
    add  $t3, $t1, $t2         # address of cand_names[i]
    lw   $a0, 0($t3)           # load the pointer value (= string address)
    li   $v0, 4                # syscall 4 = print_string
    syscall

    la   $a0, newline
    li   $v0, 4
    syscall

    addi $s0, $s0, 1           # i++
    j    cv_display_loop

cv_display_done:
    la   $a0, sep_s
    li   $v0, 4
    syscall
    la   $a0, cv_prompt
    li   $v0, 4
    syscall
    li   $v0, 5                # Read user's choice
    syscall
    move $t0, $v0              # $t0 = user's choice (1-based, 1..5)

    # ------------------------------------------------------------------
    # VALIDATE: must be 1 <= choice <= 5
    # ------------------------------------------------------------------
    blt  $t0, 1, cv_invalid
    lw   $t1, NUM_CANDS
    bgt  $t0, $t1, cv_invalid

    # ------------------------------------------------------------------
    # RECORD VOTE: convert to 0-based index, then increment array entry
    # ------------------------------------------------------------------
    addi $s0, $t0, -1          # 0-based index = choice - 1

    # Compute effective address of vote_counts[s0]
    la   $t1, vote_counts
    sll  $t2, $s0, 2           # byte offset = index * 4
    add  $t3, $t1, $t2         # effective address
    lw   $t4, 0($t3)           # load current vote count
    addi $t4, $t4, 1           # increment by 1
    sw   $t4, 0($t3)           # store updated count back to memory

    # Increment global total_votes
    la   $t1, total_votes
    lw   $t2, 0($t1)
    addi $t2, $t2, 1
    sw   $t2, 0($t1)

    # Print success: "  [OK] Vote recorded for: <name>"
    la   $a0, cv_ok_pre
    li   $v0, 4
    syscall
    la   $t1, cand_names
    sll  $t2, $s0, 2
    add  $t3, $t1, $t2
    lw   $a0, 0($t3)           # load name pointer for confirmed candidate
    li   $v0, 4
    syscall
    la   $a0, cv_ok_post
    li   $v0, 4
    syscall
    j    cv_done

cv_invalid:
    la   $a0, cv_err
    li   $v0, 4
    syscall

cv_done:
    la   $a0, sep_d
    li   $v0, 4
    syscall
    lw   $s0, 0($sp)
    lw   $ra, 4($sp)
    addi $sp, $sp, 8
    jr   $ra

# =====================================================================
# PROCEDURE: displayResults
# Description: Iterates through all candidates, printing their name,
#              vote count, and a visual ASCII bar chart.
#
# BAR CHART: inner loop prints '#' N times where N = vote_counts[i]
# Demonstrates nested loop structure in assembly.
#
# Stack frame: 8 bytes ($ra, $s0)
# =====================================================================
displayResults:
    addi $sp, $sp, -8
    sw   $ra, 4($sp)
    sw   $s0, 0($sp)

    la   $a0, sep_d
    li   $v0, 4
    syscall
    la   $a0, dr_hdr
    li   $v0, 4
    syscall
    la   $a0, sep_d
    li   $v0, 4
    syscall

    li   $s0, 0                 # i = 0

dr_loop:
    lw   $t0, NUM_CANDS
    bge  $s0, $t0, dr_all_done  # exit when i >= 5

    la   $a0, sep_s
    li   $v0, 4
    syscall

    # Print "  Candidate : <name>"
    la   $a0, dr_name
    li   $v0, 4
    syscall
    la   $t1, cand_names
    sll  $t2, $s0, 2
    add  $t3, $t1, $t2
    lw   $a0, 0($t3)
    li   $v0, 4
    syscall
    la   $a0, newline
    li   $v0, 4
    syscall

    # Load vote count for this candidate
    la   $t1, vote_counts
    sll  $t2, $s0, 2
    add  $t3, $t1, $t2
    lw   $t4, 0($t3)            # $t4 = vote_counts[i]

    # Print "  Votes     : <count> votes"
    la   $a0, dr_votes
    li   $v0, 4
    syscall
    move $a0, $t4
    li   $v0, 1
    syscall
    la   $a0, votes_sfx
    li   $v0, 4
    syscall

    # Print bar chart: "  Chart     : " + '#' * vote_count
    la   $a0, dr_bar
    li   $v0, 4
    syscall

    # INNER LOOP: print one '#' per vote
    li   $t5, 0                 # j = 0
dr_bar_loop:
    bge  $t5, $t4, dr_bar_done  # exit when j >= vote_count
    la   $a0, bar_sym
    li   $v0, 4
    syscall
    addi $t5, $t5, 1            # j++
    j    dr_bar_loop

dr_bar_done:
    la   $a0, newline
    li   $v0, 4
    syscall

    addi $s0, $s0, 1            # i++ (outer loop)
    j    dr_loop

dr_all_done:
    la   $a0, sep_d
    li   $v0, 4
    syscall
    la   $a0, dr_total
    li   $v0, 4
    syscall
    la   $t0, total_votes
    lw   $a0, 0($t0)
    li   $v0, 1
    syscall
    la   $a0, votes_sfx
    li   $v0, 4
    syscall
    la   $a0, sep_d
    li   $v0, 4
    syscall

    lw   $s0, 0($sp)
    lw   $ra, 4($sp)
    addi $sp, $sp, 8
    jr   $ra

# =====================================================================
# PROCEDURE: calculateStatistics
# Description: Single-pass O(n) scan to compute max, min, sum, avg,
#              and leading candidate index.
#
# ALGORITHM — Why single pass?
#   Naive approach: 3 separate loops = 3*N memory reads = O(3n).
#   Single-pass: all metrics in 1 loop = N reads = O(n). More efficient.
#
# INITIALIZATION TRICK:
#   Seed max/min/sum with vote_counts[0] before the loop.
#   This avoids needing a sentinel like INT_MAX or -1.
#   Loop then starts from i = 1 (5 candidates -> 4 iterations).
#
# DIV INSTRUCTION:
#   MIPS div $a, $b stores:
#     LO = quotient ($a / $b)
#     HI = remainder ($a mod $b)
#   mflo = move from LO register (get quotient)
#
# Stack frame: 24 bytes ($ra, $s0-$s4)
# $s0 = loop index i
# $s1 = max vote count
# $s2 = min vote count
# $s3 = running sum
# $s4 = index of leading candidate
# =====================================================================
calculateStatistics:
    addi $sp, $sp, -24
    sw   $ra, 20($sp)
    sw   $s0, 16($sp)
    sw   $s1, 12($sp)
    sw   $s2,  8($sp)
    sw   $s3,  4($sp)
    sw   $s4,  0($sp)

    la   $a0, sep_d
    li   $v0, 4
    syscall
    la   $a0, st_hdr
    li   $v0, 4
    syscall
    la   $a0, sep_d
    li   $v0, 4
    syscall

    # ------------------------------------------------------------------
    # INITIALIZATION: seed with first candidate's data
    # ------------------------------------------------------------------
    la   $t0, vote_counts
    lw   $s1, 0($t0)            # max = vote_counts[0]
    lw   $s2, 0($t0)            # min = vote_counts[0]
    lw   $s3, 0($t0)            # sum = vote_counts[0]
    li   $s4, 0                 # leading_idx = 0 (Alice starts as leader)
    li   $s0, 1                 # start loop from i = 1

    # ------------------------------------------------------------------
    # SINGLE-PASS STATISTICS LOOP
    # Each iteration reads one value and updates all three metrics.
    # ------------------------------------------------------------------
stats_loop:
    lw   $t0, NUM_CANDS
    bge  $s0, $t0, stats_display   # exit when i >= 5

    # Load vote_counts[i]
    la   $t1, vote_counts
    sll  $t2, $s0, 2
    add  $t3, $t1, $t2
    lw   $t4, 0($t3)             # $t4 = vote_counts[i]

    # CHECK MAX: update if current > max
    ble  $t4, $s1, stats_min     # if t4 <= max, skip update
    move $s1, $t4                # max = t4
    move $s4, $s0                # leading_idx = i

stats_min:
    # CHECK MIN: update if current < min
    bge  $t4, $s2, stats_sum     # if t4 >= min, skip update
    move $s2, $t4                # min = t4

stats_sum:
    add  $s3, $s3, $t4           # sum += vote_counts[i]

    addi $s0, $s0, 1             # i++
    j    stats_loop

stats_display:
    # Compute average: sum / NUM_CANDS (integer division)
    lw   $t0, NUM_CANDS
    div  $s3, $t0                # LO = s3 / t0; HI = s3 mod t0
    mflo $t1                     # $t1 = average (truncated integer)

    # Print all statistics
    la   $a0, st_cands
    li   $v0, 4
    syscall

    la   $a0, st_total
    li   $v0, 4
    syscall
    la   $t2, total_votes
    lw   $a0, 0($t2)
    li   $v0, 1
    syscall
    la   $a0, votes_sfx
    li   $v0, 4
    syscall

    la   $a0, sep_s
    li   $v0, 4
    syscall

    la   $a0, st_high
    li   $v0, 4
    syscall
    move $a0, $s1
    li   $v0, 1
    syscall
    la   $a0, votes_sfx
    li   $v0, 4
    syscall

    la   $a0, st_low
    li   $v0, 4
    syscall
    move $a0, $s2
    li   $v0, 1
    syscall
    la   $a0, votes_sfx
    li   $v0, 4
    syscall

    la   $a0, st_avg
    li   $v0, 4
    syscall
    move $a0, $t1
    li   $v0, 1
    syscall
    la   $a0, votes_sfx
    li   $v0, 4
    syscall

    la   $a0, st_top
    li   $v0, 4
    syscall
    la   $t2, cand_names
    sll  $t3, $s4, 2
    add  $t5, $t2, $t3
    lw   $a0, 0($t5)
    li   $v0, 4
    syscall
    la   $a0, newline
    li   $v0, 4
    syscall

    # Top candidate percentage: (max * 100) / total  [avoid /0]
    la   $a0, st_pct_pre
    li   $v0, 4
    syscall
    la   $t2, total_votes
    lw   $t3, 0($t2)
    beq  $t3, $zero, stats_pct_zero   # skip if no votes yet
    li   $t5, 100
    mul  $t6, $s1, $t5               # max * 100
    div  $t6, $t3                     # / total_votes
    mflo $a0                          # quotient = percentage
    li   $v0, 1
    syscall
    la   $a0, st_pct_post
    li   $v0, 4
    syscall
    j    stats_pct_done

stats_pct_zero:
    li   $a0, 0
    li   $v0, 1
    syscall
    la   $a0, st_pct_post
    li   $v0, 4
    syscall

stats_pct_done:
    la   $a0, sep_d
    li   $v0, 4
    syscall

    lw   $s4,  0($sp)
    lw   $s3,  4($sp)
    lw   $s2,  8($sp)
    lw   $s1, 12($sp)
    lw   $s0, 16($sp)
    lw   $ra, 20($sp)
    addi $sp, $sp, 24
    jr   $ra

# =====================================================================
# PROCEDURE: findWinner
# Description: Two-phase winner detection with complete tie handling.
#
# ALGORITHM:
# PHASE 1 — Find maximum vote count (linear scan O(n)):
#   max_votes = vote_counts[0]
#   winner_idx = 0
#   for i = 1..4:
#     if vote_counts[i] > max_votes:
#       max_votes = vote_counts[i]
#       winner_idx = i
#
# PHASE 2 — Count how many candidates share the maximum (O(n)):
#   tie_count = 0
#   for i = 0..4:
#     if vote_counts[i] == max_votes: tie_count++
#
# DECLARE:
#   if tie_count == 1: single winner (output winner name)
#   if tie_count  > 1: tie (output all tied names)
#
# WHY TWO PHASES?
#   We cannot know there is a tie until we know what the maximum IS.
#   That requires one complete scan first. The second scan then
#   identifies ALL candidates at that maximum.
#
# Stack frame: 20 bytes ($ra, $s0-$s3)
# $s0 = loop index i
# $s1 = max_votes
# $s2 = winner_idx (first candidate with max votes)
# $s3 = tie_count
# =====================================================================
findWinner:
    addi $sp, $sp, -20
    sw   $ra, 16($sp)
    sw   $s0, 12($sp)
    sw   $s1,  8($sp)
    sw   $s2,  4($sp)
    sw   $s3,  0($sp)

    la   $a0, sep_d
    li   $v0, 4
    syscall
    la   $a0, wn_hdr
    li   $v0, 4
    syscall
    la   $a0, sep_d
    li   $v0, 4
    syscall

    # Guard: check total_votes > 0 before declaring winner
    la   $t0, total_votes
    lw   $t1, 0($t0)
    bne  $t1, $zero, wn_phase1

    la   $a0, wn_novotes
    li   $v0, 4
    syscall
    j    wn_done

    # ------------------------------------------------------------------
    # PHASE 1: Find maximum vote count
    # ------------------------------------------------------------------
wn_phase1:
    la   $t0, vote_counts
    lw   $s1, 0($t0)            # max_votes = vote_counts[0]
    li   $s2, 0                 # winner_idx = 0
    li   $s0, 1                 # start from i = 1

wn_max_loop:
    lw   $t0, NUM_CANDS
    bge  $s0, $t0, wn_phase2   # done when i >= 5

    la   $t1, vote_counts
    sll  $t2, $s0, 2
    add  $t3, $t1, $t2
    lw   $t4, 0($t3)           # vote_counts[i]

    ble  $t4, $s1, wn_max_next # skip if not strictly greater
    move $s1, $t4              # new max found
    move $s2, $s0              # update winner_idx

wn_max_next:
    addi $s0, $s0, 1
    j    wn_max_loop

    # ------------------------------------------------------------------
    # PHASE 2: Count how many candidates share max_votes (tie check)
    # ------------------------------------------------------------------
wn_phase2:
    li   $s0, 0                # i = 0
    li   $s3, 0                # tie_count = 0

wn_tie_loop:
    lw   $t0, NUM_CANDS
    bge  $s0, $t0, wn_declare

    la   $t1, vote_counts
    sll  $t2, $s0, 2
    add  $t3, $t1, $t2
    lw   $t4, 0($t3)

    bne  $t4, $s1, wn_tie_next # not at max, skip
    addi $s3, $s3, 1           # tie_count++

wn_tie_next:
    addi $s0, $s0, 1
    j    wn_tie_loop

    # ------------------------------------------------------------------
    # DECLARE WINNER or TIE
    # ------------------------------------------------------------------
wn_declare:
    li   $t0, 1
    beq  $s3, $t0, wn_single   # exactly 1 at max -> clear winner

    # TIE: display message and list all tied candidates
    la   $a0, wn_tie_pre
    li   $v0, 4
    syscall
    move $a0, $s1
    li   $v0, 1
    syscall
    la   $a0, wn_tie_post
    li   $v0, 4
    syscall

    li   $s0, 0                # i = 0 for tie listing loop
wn_tie_list:
    lw   $t0, NUM_CANDS
    bge  $s0, $t0, wn_done

    la   $t1, vote_counts
    sll  $t2, $s0, 2
    add  $t3, $t1, $t2
    lw   $t4, 0($t3)
    bne  $t4, $s1, wn_tie_list_next   # skip if not tied

    la   $a0, wn_tied
    li   $v0, 4
    syscall
    la   $t1, cand_names
    sll  $t2, $s0, 2
    add  $t3, $t1, $t2
    lw   $a0, 0($t3)
    li   $v0, 4
    syscall
    la   $a0, newline
    li   $v0, 4
    syscall

wn_tie_list_next:
    addi $s0, $s0, 1
    j    wn_tie_list

wn_single:
    # Single winner found — display name and vote count
    la   $a0, wn_star
    li   $v0, 4
    syscall
    la   $t1, cand_names
    sll  $t2, $s2, 2
    add  $t3, $t1, $t2
    lw   $a0, 0($t3)            # winner's name pointer
    li   $v0, 4
    syscall
    la   $a0, wn_with
    li   $v0, 4
    syscall
    move $a0, $s1
    li   $v0, 1
    syscall
    la   $a0, votes_sfx
    li   $v0, 4
    syscall

wn_done:
    la   $a0, sep_d
    li   $v0, 4
    syscall
    lw   $s3,  0($sp)
    lw   $s2,  4($sp)
    lw   $s1,  8($sp)
    lw   $s0, 12($sp)
    lw   $ra, 16($sp)
    addi $sp, $sp, 20
    jr   $ra

# =====================================================================
# PROCEDURE: resetElection
# Description: Resets all vote data to zero using explicit array
#              traversal and sw (store word) instructions.
#
# CORE CONCEPT — Array Zeroing Loop:
#   This is the assembly equivalent of:
#     for (i = 0; i < NUM_CANDS; i++) vote_counts[i] = 0;
#   or equivalently: memset(vote_counts, 0, NUM_CANDS * 4);
#
#   In MIPS we compute each address manually and use sw $zero:
#     base = address of vote_counts[0]
#     for i in 0..NUM_CANDS-1:
#       offset = i * 4             (sll i, 2)
#       addr   = base + offset     (add)
#       memory[addr] = 0           (sw $zero, 0(addr))
#
# WHY THIS MATTERS:
#   Forgetting to zero buffers is a classic systems bug.
#   In C: reading uninitialized memory -> undefined behavior.
#   In embedded: stale data from previous power cycle -> wrong results.
#   This module demonstrates the habit of explicit memory cleanup.
#
# Stack frame: 8 bytes ($ra, $s0)
# $s0 = loop index i
# =====================================================================
resetElection:
    addi $sp, $sp, -8
    sw   $ra, 4($sp)
    sw   $s0, 0($sp)

    la   $a0, sep_d
    li   $v0, 4
    syscall
    la   $a0, rs_hdr
    li   $v0, 4
    syscall
    la   $a0, rs_warn
    li   $v0, 4
    syscall
    la   $a0, rs_confirm
    li   $v0, 4
    syscall

    li   $v0, 5                 # Read confirmation
    syscall
    move $t0, $v0

    li   $t1, 1
    bne  $t0, $t1, rst_cancel  # If user didn't enter 1, cancel

    # ------------------------------------------------------------------
    # RESET LOOP: zero each element of vote_counts[]
    # ------------------------------------------------------------------
    li   $s0, 0                 # i = 0
    la   $t0, vote_counts       # base address of the array

rst_loop:
    lw   $t1, NUM_CANDS
    bge  $s0, $t1, rst_loop_done   # exit when i >= 5

    # Show clearing progress for educational transparency
    la   $a0, rs_clearing
    li   $v0, 4
    syscall
    move $a0, $s0               # print index i
    li   $v0, 1
    syscall
    la   $a0, rs_cleared
    li   $v0, 4
    syscall

    # Compute address and store zero
    sll  $t1, $s0, 2            # byte offset = i * 4
    add  $t2, $t0, $t1          # effective address = base + offset
    sw   $zero, 0($t2)          # vote_counts[i] = 0  <-- KEY OPERATION

    addi $s0, $s0, 1            # i++
    j    rst_loop

rst_loop_done:
    # Reset global counters and MMIO registers to initial state
    la   $t0, total_votes
    sw   $zero, 0($t0)

    la   $t0, mmio_ctrl_reg
    sw   $zero, 0($t0)
    la   $t0, mmio_data_reg
    sw   $zero, 0($t0)
    la   $t0, mmio_stat_reg
    sw   $zero, 0($t0)
    la   $t0, mmio_active_term
    sw   $zero, 0($t0)
    la   $t0, timer_counter
    sw   $zero, 0($t0)

    la   $a0, rs_done
    li   $v0, 4
    syscall
    j    rst_finish

rst_cancel:
    la   $a0, rs_cancel
    li   $v0, 4
    syscall

rst_finish:
    la   $a0, sep_d
    li   $v0, 4
    syscall
    lw   $s0, 0($sp)
    lw   $ra, 4($sp)
    addi $sp, $sp, 8
    jr   $ra

# =====================================================================
# PROCEDURE: simulateTerminal
# Description: Demonstrates Memory-Mapped I/O (MMIO) concepts by
#              walking through a simulated 3-phase terminal activation.
#
# MMIO STATE MACHINE:
#   IDLE (0) -> ACTIVE (2) [write to Control Register]
#            -> DATA_READY  [write to Data Register]
#            -> COMPLETE (3) [hardware sets Status Register]
#
# REAL vs SIMULATED:
#   Real HW:  sw $t0, 0xFFFF0000($zero)  <- actual HW address
#   Simulated: sw $t0, mmio_ctrl_reg     <- our .data variable
#   The assembly instructions are IDENTICAL; only the target address
#   differs. This is the core insight of MMIO.
#
# Stack frame: 8 bytes ($ra, $s0)
# $s0 = terminal ID chosen by user
# =====================================================================
simulateTerminal:
    addi $sp, $sp, -8
    sw   $ra, 4($sp)
    sw   $s0, 0($sp)

    la   $a0, sep_d
    li   $v0, 4
    syscall
    la   $a0, mm_hdr
    li   $v0, 4
    syscall
    la   $a0, mm_intro
    li   $v0, 4
    syscall
    la   $a0, sep_s
    li   $v0, 4
    syscall
    la   $a0, mm_map_hdr
    li   $v0, 4
    syscall
    la   $a0, mm_map1
    li   $v0, 4
    syscall
    la   $a0, mm_map2
    li   $v0, 4
    syscall
    la   $a0, mm_map3
    li   $v0, 4
    syscall
    la   $a0, sep_s
    li   $v0, 4
    syscall

    la   $a0, mm_sel
    li   $v0, 4
    syscall
    li   $v0, 5
    syscall
    move $s0, $v0               # $s0 = terminal ID (1, 2, or 3)

    blt  $s0, 1, mmio_bad_id
    bgt  $s0, 3, mmio_bad_id

    # ------------------------------------------------------------------
    # MMIO WRITE 1: Control Register -> ACTIVATE terminal
    # Real code would be: sw $t0, 0xFFFF0000
    # ------------------------------------------------------------------
    la   $a0, mm_act1
    li   $v0, 4
    syscall

    li   $t0, 2                 # Status code: ACTIVE
    la   $t1, mmio_stat_reg
    sw   $t0, 0($t1)            # Status Register = ACTIVE
    la   $t1, mmio_ctrl_reg
    li   $t0, 1
    sw   $t0, 0($t1)            # Control Register = 1 (activated)
    la   $t1, mmio_active_term
    sw   $s0, 0($t1)            # Record terminal ID

    la   $a0, mm_act2
    li   $v0, 4
    syscall
    move $a0, $s0
    li   $v0, 1
    syscall
    la   $a0, mm_act3
    li   $v0, 4
    syscall

    # ------------------------------------------------------------------
    # READ VOTE from user (simulates voter pressing button on terminal)
    # ------------------------------------------------------------------
    la   $a0, mm_vote_q
    li   $v0, 4
    syscall
    li   $v0, 5
    syscall
    move $t2, $v0               # $t2 = vote value (1-5)

    blt  $t2, 1, mmio_bad_vote
    lw   $t3, NUM_CANDS
    bgt  $t2, $t3, mmio_bad_vote

    # ------------------------------------------------------------------
    # MMIO WRITE 2: Data Register <- vote value
    # Real code would be: sw $t2, 0xFFFF0004
    # ------------------------------------------------------------------
    la   $a0, mm_dreg
    li   $v0, 4
    syscall
    la   $t3, mmio_data_reg
    sw   $t2, 0($t3)            # Data Register = vote value

    # ------------------------------------------------------------------
    # MMIO WRITE 3: Status Register -> COMPLETE
    # Real HW: firmware sets this; we simulate it directly
    # ------------------------------------------------------------------
    la   $a0, mm_commit
    li   $v0, 4
    syscall
    li   $t0, 3                 # Status: COMPLETE
    la   $t3, mmio_stat_reg
    sw   $t0, 0($t3)

    la   $a0, mm_done1
    li   $v0, 4
    syscall
    move $a0, $s0
    li   $v0, 1
    syscall
    la   $a0, mm_done2
    li   $v0, 4
    syscall

    # Record the vote in vote_counts[] (would be done by ISR in real HW)
    addi $t2, $t2, -1           # convert to 0-based index
    la   $t3, vote_counts
    sll  $t4, $t2, 2
    add  $t5, $t3, $t4
    lw   $t6, 0($t5)
    addi $t6, $t6, 1
    sw   $t6, 0($t5)
    la   $t3, total_votes
    lw   $t4, 0($t3)
    addi $t4, $t4, 1
    sw   $t4, 0($t3)

    j    mmio_end

mmio_bad_id:
    la   $a0, mm_invalid
    li   $v0, 4
    syscall
    j    mmio_end

mmio_bad_vote:
    la   $a0, mm_inv_vote
    li   $v0, 4
    syscall

mmio_end:
    la   $a0, sep_d
    li   $v0, 4
    syscall
    lw   $s0, 0($sp)
    lw   $ra, 4($sp)
    addi $sp, $sp, 8
    jr   $ra

# =====================================================================
# PROCEDURE: liveUpdate
# Description: Software simulation of a hardware timer that triggers
#              periodic election display refreshes.
#
# TIMER ISR CONCEPT:
#   Real hardware: timer fires interrupt every N ms.
#   CPU: saves state -> jumps to ISR -> updates display -> restores -> returns.
#   Our simulation: loop counter = ticks; every N ticks call displayResults.
#
# MODULO CHECK:
#   We use the MIPS div instruction's HI register (remainder):
#     div $tick, $interval   -> HI = tick mod interval
#     mfhi $t0               -> get remainder
#     if $t0 == 0: this is a refresh tick
#   This fires displayResults every 'update_interval' ticks.
#
# Stack frame: 16 bytes ($ra, $s0-$s2)
# $s0 = current tick
# $s1 = total ticks to run
# $s2 = refresh interval
# =====================================================================
liveUpdate:
    addi $sp, $sp, -16
    sw   $ra, 12($sp)
    sw   $s0,  8($sp)
    sw   $s1,  4($sp)
    sw   $s2,  0($sp)

    la   $a0, sep_d
    li   $v0, 4
    syscall
    la   $a0, lu_hdr
    li   $v0, 4
    syscall
    la   $a0, lu_intro
    li   $v0, 4
    syscall
    la   $a0, lu_concept
    li   $v0, 4
    syscall
    la   $a0, sep_s
    li   $v0, 4
    syscall

    la   $a0, lu_rounds
    li   $v0, 4
    syscall
    li   $v0, 5
    syscall
    move $s1, $v0               # $s1 = total ticks to simulate

    # Clamp to [1..10]
    bge  $s1, 1, lu_clamp_hi
    li   $s1, 1
lu_clamp_hi:
    ble  $s1, 10, lu_start
    li   $s1, 10

lu_start:
    li   $s0, 0                 # current tick = 0
    la   $t0, update_interval
    lw   $s2, 0($t0)            # refresh interval from memory
    la   $t0, timer_counter
    sw   $zero, 0($t0)

    # ------------------------------------------------------------------
    # TIMER SIMULATION LOOP
    # ------------------------------------------------------------------
lu_timer_loop:
    bge  $s0, $s1, lu_fin_label # stop when tick >= total

    addi $s0, $s0, 1            # tick++
    la   $t0, timer_counter
    sw   $s0, 0($t0)            # update timer_counter in memory

    la   $a0, lu_tick
    li   $v0, 4
    syscall
    move $a0, $s0
    li   $v0, 1
    syscall
    la   $a0, newline
    li   $v0, 4
    syscall

    # Check if this is a refresh tick: tick mod interval == 0?
    div  $s0, $s2               # HI = tick mod interval
    mfhi $t0                    # remainder
    bne  $t0, $zero, lu_timer_loop   # not a refresh tick

    # REFRESH TICK: simulate ISR -> call displayResults
    la   $a0, lu_refresh
    li   $v0, 4
    syscall
    jal  displayResults         # display current state (our "ISR")
    j    lu_timer_loop

lu_fin_label:
    la   $a0, lu_fin
    li   $v0, 4
    syscall
    la   $a0, sep_d
    li   $v0, 4
    syscall

    lw   $s2,  0($sp)
    lw   $s1,  4($sp)
    lw   $s0,  8($sp)
    lw   $ra, 12($sp)
    addi $sp, $sp, 16
    jr   $ra

# =====================================================================
# END OF VOTING SYSTEM SIMULATOR
# =====================================================================
