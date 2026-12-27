# Bellman-Ford on the processor

Routers that run RIP work out the cheapest routes with the algorithm of Bellman and Ford. Here it runs on the pipelined MIPS
processor, and every answer is compared with a reference that is proven right.

| Part | Who wrote it | What is known about it |
|---|---|---|
| The reference, `proof/src/Model.antt` | Claude | **Proven** right by AnTT, the proof checker of Anthropic's [Rattle](https://github.com/anthropics/rattle) language, for every network |
| The assembly program, `programs/bellman_ford.asm` | NVIDIA Nemotron 3.5 Super VL | **Tested** on random networks, not proven |
| The processor, `rtl` | | **Tested** in simulation, not proven |

So a bug in the program or the processor that none of the networks brings out would go unnoticed.

## What the proof says

`proof/src/Contract.antt` says what a table of cheapest routes is, without saying how to work it out:

- An entry is the cost of a route that exists, or it is `far` and there is no route at all.
- No route to that router is cheaper than its entry.

`proof/src/Proof.antt` proves that the reference meets this (`bellman_ford_right`), and that no other table does
(`only_one_answer`). It holds for any number of routers, any links between them and any source, if costs are whole numbers from
0 up and `far` is greater than n - 1 times the highest cost. On the processor there are at most 16 routers and costs up to
2,000, so the most expensive route is 30,000, and `far` is 32,767.

Negative costs are left out. Routing protocols don't have them.

## What came out of it

- **The program agrees with the reference on 10,000 random networks**, with 302,054 links and 90,318 answers. In 21,261 of these the
  right answer is "no route". That was in Verilator. 100 other networks agree in Icarus Verilog.
- **Nemotron wrote a right program at the first try in 4 of 5 conversations.** The fifth was still wrong after 6 tries: it read the
  number of links from byte 32 instead of byte 128. All five together cost 4 cents, and `nemotron_runs.json` has every answer.
  The program here is the fastest of the four.
- A network takes 5,709 clock cycles on average and 23,440 at most. At 145 MHz that is 39 and 162 µs.
- **The test notices bugs in the processor**, but not every kind. Four of five bugs that were planted in the forwarding, the flush and
  the branches made it fail. The fifth, a missing stall after `lw`, went unnoticed, because this program never uses a loaded
  value in the very next instruction. `PIPELINE_TB` catches that one.

## The data memory

| Word | Content |
|---|---|
| 0 | n, the number of routers, 2 to 16 |
| 1 to n | the answer: the cheapest cost from router 1 to each router, or 32767 (`7FFF`) if no route leads there |
| 32 | m, the number of links, 0 to 70 |
| from 33 on | three words for each link: from, to, cost. A link goes one way |

The answers are where the 7-segment digits show results, so the program should also work on the board. That hasn't been tried.

## Run it

You need Python 3.10, Verilator 5 (`sudo apt install verilator`) and AnTT. The script `testbench-agent/get_antt.sh` in
[proven-testbench](https://github.com/bofadesium/proven-testbench) builds AnTT in about 20 minutes.

```sh
export ANTT_HOME=~/proven-testbench/testbench-agent/tools/antt
python3 bellman_ford/check.py                                       # 10,000 networks, in about half a minute
python3 bellman_ford/check.py --simulator iverilog --networks 100   # with Icarus Verilog
python3 bellman_ford/ask_nemotron.py                                # has Nemotron write the program again (needs the key in .env)
```

`check.py` first has AnTT check the proof. Then AnTT works out the right answers from the proven reference itself, so there is no
second copy of the algorithm to trust. Each network runs on the processor with random numbers in all other words of the memory.
