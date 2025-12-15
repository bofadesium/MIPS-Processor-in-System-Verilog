if {[file exists work]} {
	vdel -lib work -all
}
vlib work
vmap work work

### ---------------------------------------------- ###
### Compile code ###
### Enter files here; copy line for multiple files ###
vlog -sv -work work [pwd]/TOP_LEVEL_TB.sv
vlog -sv -work work [pwd]/TOP_LEVEL.sv
vlog -sv -work work [pwd]/INSTRUCTION_MEMORY.sv
vlog -sv -work work [pwd]/PROGRAM_COUNTER.sv
vlog -sv -work work [pwd]/REGISTERS.sv
vlog -sv -work work [pwd]/ALU.sv
vlog -sv -work work [pwd]/CONTROL.sv
vlog -sv -work work [pwd]/DATA_MEMORY.sv
vlog -sv -work work [pwd]/RISING_EDGE.sv
vlog -sv -work work [pwd]/BUTTON_CONTROL.sv

### ---------------------------------------------- ###
### Load design for simulation ###
### Replace topLevelModule with the name of your top level module (no .sv) ###
### Do not duplicate! ###
vsim -voptargs=+acc TOP_LEVEL_TB

### ---------------------------------------------- ###
### Add waves here ###
### Use add wave * to see all signals ###
add wave *

### Force waves here ###

### ---------------------------------------------- ###
### Run simulation ###
### Do not modify ###
# to see your design hierarchy and signals 
view structure 

# to see all signal names and current values
view signals 

### ---------------------------------------------- ###
### Edit run time ###
run 10000

### ---------------------------------------------- ###
### Will create large wave window and zoom to show all signals
view -undock wave
wave zoomfull 