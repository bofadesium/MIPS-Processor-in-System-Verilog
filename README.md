# SystemVerilog projects for the DE2-115 board

A calculator, a pipelined MIPS processor, and a routing algorithm that runs on the processor, from the first project to the latest.

## Contents

1. [FIFO Calculator Hierarchical](#fifo-calculator-hierarchical)
2. [MIPS Processor](#mips-processor)
   - [On the board](#on-the-board)
   - [How it works](#how-it-works)
   - [Test it](#test-it)
   - [Measure the clock](#measure-the-clock)
   - [The Nemotron agent](#the-nemotron-agent)
3. [Bellman-Ford](#bellman-ford)

## FIFO Calculator Hierarchical

A 6-bit calculator that stores up to eight entries in a FIFO and shows the answers one after the other. Its code is in
[rattle-couplet-fpga](https://github.com/bofadesium/rattle-couplet-fpga/tree/008bd98/fpga/lab9), not here.

Checking it with a proven answer key brought out two bugs, in the [overflow light](https://github.com/bofadesium/proven-testbench/tree/main/testbench-agent/designs/lab9ALU) and in
[what the digits show when the memory is full](https://github.com/bofadesium/proven-testbench/tree/main/testbench-agent/designs/lab9Queue). Both links have a corrected version.

## MIPS Processor

A MIPS processor with five pipeline stages for the DE2-115 board (Cyclone IV E, EP4CE115F29C7). You enter a program and its
data with 16 switches, and look at the results on the 7-segment digits, one for each press of a button. After power-up it
already has a bubble sort and 12 numbers.

It runs `add`, `addi`, `beq`, `bne`, `lw` and `sw`, and also `slt`, which the bubble sort needs to compare two numbers, and
`sub`.

### On the board

1. Open `MIPS_PROCESSOR.qpf` in Quartus, choose **Processing > Start Compilation**, and load
   `output_files/TOP_LEVEL.sof` with **Tools > Programmer**.
2. Put all switches down. The sort is done at once, and the digits show `01  FFA6`: the first value is FFA6, which is -90.
3. Press KEY1 for the next value, and KEY2 for the one before.

| | Loading (SW17 up) | Running (SW17 down) |
|---|---|---|
| SW16 | down: instructions, up: data | up: show the upper 16 bits of the value |
| SW15 to SW0 | half of a word | |
| KEY1 | store this half and go on | next value |
| KEY2 | go back one word | value before |
| KEY0 | start again at address 0 | run the program again |
| HEX7, HEX6 | address of the word | number of the value, from 1 |
| HEX5, HEX4 | `1` instructions or `d` data, then `H` upper or `L` lower half | |
| HEX3 to HEX0 | the switches | the value, or `----` until the program ends |
| Green LEDs | LEDG1 on, and LEDG2 for the lower half | LEDG0 when the program has ended |

Numbers are hexadecimal, and negative ones are in two's complement. LEDG8 is on when the processor has its clock.

#### Enter your own program

1. Put SW17 up, and press KEY0 to start at address 0.
2. Set the upper 16 bits of the first word and press KEY1. Set the lower 16 bits and press KEY1. Go on with the next word.
3. Put SW16 up and enter the data in the same way. Word 0 is the number of values, and the values follow it.
4. Put SW17 and SW16 down to run it.

[`programs/bubble_sort_switches.md`](programs/bubble_sort_switches.md) lists every switch setting for the bubble sort. For
another program, write it like [`programs/bubble_sort.asm`](programs/bubble_sort.asm) and make that list with
`tools/assemble.py`. End it with a branch to itself (`done: beq $zero, $zero, done`), because that is how the processor
knows that it can show the results. Registers are 0 only after loading the `.sof`, so set the ones you use. Both memories have 256 words. Sorting changes the data memory, so enter the values again,
or load the `.sof` again, for a new run.

### How it works

`rtl/TOP_LEVEL.sv` only connects modules. Every other file in `rtl` is one module without modules inside.

| Stage | Modules |
|---|---|
| IF | `PROGRAM_COUNTER`, `ADDER`, `INSTRUCTION_MEMORY`, `IF_ID` |
| ID | `CONTROL`, `REGISTERS`, `SIGN_EXTEND`, `HAZARD_UNIT`, `ID_EX` |
| EX | `FORWARDING_UNIT`, `MUX2`, `MUX3`, `ALU`, `ADDER`, `EX_MEM` |
| MEM | `DATA_MEMORY`, `MUX2`, `BRANCH_UNIT`, `HALT_DETECT`, `MEM_WB` |
| WB | `REGISTERS`, which stores the result |
| Board | `CLOCK_PLL`, `SYNCHRONIZER`, `RESET_CONTROL`, `RISING_EDGE`, `BUTTON_CONTROL`, `PROGRAM_LOADER`, `RESULT_VIEWER`, `DISPLAY_CONTROL`, `SEVEN_SEGMENT` |

Three things were added to the usual textbook datapath, because the bubble sort goes wrong without them:

- **Forwarding:** an instruction gets a value from the MEM or WB stage when the register file doesn't have it yet.
- **Stall:** the instruction after a `lw` waits one cycle if it needs the loaded value.
- **Flush:** a branch is decided in MEM, so after a taken branch the three instructions behind it are thrown away. There is
  no branch delay slot.

The clock is 145 MHz, made from the board's 50 MHz by a PLL. `PLL_MULTIPLY` and `PLL_DIVIDE` in `TOP_LEVEL.qsf` set it. At this
speed the bubble sort of 16 values in reverse order takes 1627 cycles, or 11.2 µs.

### Test it

You need Python 3.10 and [Icarus Verilog](https://steveicarus.github.io/iverilog/) 12 (`sudo apt install iverilog`).

```sh
python3 tools/run_tests.py              # everything, in a few seconds
python3 tools/run_tests.py ALU CONTROL  # only these
```

Every module has a testbench in `tb`. Two more test the whole processor:

- `TOP_LEVEL_TB` uses it like a person: it enters the bubble sort and 10 to 21 values with the switches, and reads the sorted
  values from the digits.
- `PIPELINE_TB` runs 480 random programs in which almost every instruction depends on the ones before it, and compares the
  memory with a simple model that finishes one instruction at a time.

### Measure the clock

```sh
python3 tools/measure_clock.py --seeds 1 2 3
```

The circuit reaches 151.5 MHz on average over three compilations, for the slowest chip at 85 °C. The first version reached
86.7 MHz. The tool compiles a copy of the project in Quartus and asks the timing analyzer how fast the clock can be. It takes about a
minute. With `--target 29/10` it checks the PLL setting instead.

### The Nemotron agent

Two tools ask NVIDIA Nemotron 3.5 Super VL, on Nebius Token Factory, for ideas. Simulations and Quartus decide which of them
count, so a wrong idea can't get in. Put your key in `.env` (see `.env.example`), and never commit it.

```sh
python3 tools/test_testbenches.py --budget 1
python3 tools/optimize_clock.py --rounds 6 --budget 1
```

- `test_testbenches.py` has Nemotron plant bugs in each module and checks that its testbench notices them. The bugs are kept
  in `tb/bugs`, and `--replay` tries them again without a key.
- `optimize_clock.py` shows Nemotron the slowest paths and has it change the circuit. A change stays if all testbenches pass
  and the sort gets faster on average over three compilations. Nemotron can't change the two testbenches of the whole
  processor. `--hint @tools/hints/memory.txt` gives it advice from an engineer.

The budget is in US dollars.

What came out of it. Both tools together have used about $1.90:

| Clock | What changed | Where the idea came from |
|---|---|---|
| 86.7 MHz | first version | |
| 104.8 MHz | Quartus settings | Nemotron |
| 103.5 MHz | the instruction memory works in IF, and the ALU has one adder | advice, written by Nemotron |
| 105.1 MHz | the registers are in block RAM | advice, written by Nemotron |
| 151.5 MHz | the data memory works in MEM, with an address adder of its own | advice, written by Nemotron |

Without advice, Nemotron found no circuit change that helped. The advice in `tools/hints` was written by Claude from a version it had sped up by
hand. The third row is slower alone, but the last one builds on it. `results/clock.json` has every attempt, also the
refused ones.

## Bellman-Ford

[`bellman_ford`](bellman_ford/README.md) runs the routing algorithm of Bellman and Ford on the processor. Nemotron wrote the assembly,
and 10,000 random networks give the same answers as a reference that is proven right. The program and the processor are tested, not
proven.
