create_clock -name CLOCK_50 -period 20.000 [get_ports CLOCK_50]
derive_pll_clocks
derive_clock_uncertainty

# People press buttons and read digits, so these have no timing to meet. INPUT_SYNC brings the inputs, and the PLL's
# locked signal, into the processor's clock.
set_false_path -from [get_ports {KEY[*] SW[*]}]
set_false_path -to   [get_ports {HEX*[*] LEDR[*] LEDG[*]}]
set_false_path -to   [get_registers {*INPUT_SYNC|stage_one[*]}]
