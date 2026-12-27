// 32-bit MIPS processor with five pipeline stages, for the DE2-115 board.
// This file only connects modules. The names follow the datapath diagram: the
// last letter of a signal is its stage (F, D, E, M or W).
//
//   KEY0  reset: run the program from the start
//   KEY1  loading: store 16 switches. Running: next result
//   KEY2  loading: go back one word.   Running: previous result
//   SW17  1: load, 0: run
//   SW16  loading: 0 instructions, 1 data. Running: 1 shows the upper 16 bits
//   SW15-SW0  half of a word
module TOP_LEVEL #(
	parameter PLL_MULTIPLY = 1,
	parameter PLL_DIVIDE   = 1,
	parameter PROGRAM_FILE = "programs/bubble_sort.hex",
	parameter DATA_FILE    = "programs/bubble_sort_data.hex"
)
(
	input  logic        CLOCK_50,
	input  logic [3:0]  KEY,
	input  logic [17:0] SW,

	output logic [6:0]  HEX0, HEX1, HEX2, HEX3, HEX4, HEX5, HEX6, HEX7,
	output logic [17:0] LEDR,
	output logic [8:0]  LEDG
);

	// ---------------------------------------------------------------- clock and inputs
	logic        clock, pll_locked, locked;
	logic [17:0] switches;
	logic [3:0]  keys; // 1: pressed
	logic        load_mode, option;
	logic        system_reset, cpu_reset;
	logic        press_main, press_back;
	logic        load_enter, load_back, view_next, view_back;

	assign load_mode = switches[17];
	assign option    = switches[16];

	CLOCK_PLL #(.MULTIPLY(PLL_MULTIPLY), .DIVIDE(PLL_DIVIDE)) CLOCKGEN
	(
	.clock_50(CLOCK_50),
	.clock(clock),
	.locked(pll_locked)
	);

	SYNCHRONIZER #(.WIDTH(23)) INPUT_SYNC
	(
	.clock(clock),
	.async_signal({pll_locked, ~KEY, SW}),
	.sync_signal({locked, keys, switches})
	);

	RESET_CONTROL RESETS
	(
	.clock(clock),
	.locked(locked),
	.reset_button(keys[0]),
	.load_mode(load_mode),
	.system_reset(system_reset),
	.cpu_reset(cpu_reset)
	);

	RISING_EDGE MAIN_EDGE (.clock(clock), .signal(keys[1]), .rise_edge(press_main));
	RISING_EDGE BACK_EDGE (.clock(clock), .signal(keys[2]), .rise_edge(press_back));

	BUTTON_CONTROL MAIN_BUTTON
	(
	.clock(clock),
	.reset(system_reset),
	.wr_en(load_mode),
	.btn(press_main),
	.w_en(load_enter),
	.r_en(view_next)
	);

	BUTTON_CONTROL BACK_BUTTON
	(
	.clock(clock),
	.reset(system_reset),
	.wr_en(load_mode),
	.btn(press_back),
	.w_en(load_back),
	.r_en(view_back)
	);

	// ---------------------------------------------------------------- loading from the switches
	logic        load_instruction, load_data, lower;
	logic [7:0]  load_write_address, load_address;
	logic [31:0] load_word;

	PROGRAM_LOADER LOADER
	(
	.clock(clock),
	.reset(system_reset),
	.enter(load_enter),
	.back(load_back),
	.select_data(option),
	.switches(switches[15:0]),
	.instruction_write(load_instruction),
	.data_write(load_data),
	.write_address(load_write_address),
	.write_data(load_word),
	.address(load_address),
	.lower(lower)
	);

	// ---------------------------------------------------------------- signals of the pipeline
	logic [31:0] PCNextF, PCF, PCPlus4F;

	logic        ValidD, RegWriteD, MemtoRegD, MemWriteD, BranchEqD, BranchNeD, ALUSrcD, RegDstD;
	logic [2:0]  ALUControlD;
	logic [31:0] InstrF, InstrD, PCPlus4D, RD1D, RD2D, SignImmD;
	logic        ValidF;

	logic        RegWriteE, MemtoRegE, MemWriteE, BranchEqE, BranchNeE, ALUSrcE, RegDstE, ZeroE;
	logic [2:0]  ALUControlE;
	logic [31:0] RD1E, RD2E, SrcAE, SrcBE, WriteDataE, SignImmE, ALUResultE, PCPlus4E, PCBranchE;
	logic [4:0]  RsE, RtE, RdE, WriteRegE;
	logic [1:0]  ForwardAE, ForwardBE;

	logic        RegWriteM, MemtoRegM, MemWriteM, BranchEqM, BranchNeM, ZeroM, PCSrcM;
	logic [31:0] ALUOutM, WriteDataM, PCBranchM;
	logic [4:0]  WriteRegM;

	logic        RegWriteW, MemtoRegW;
	logic [31:0] ALUOutW, ReadDataW, ResultW;
	logic [4:0]  WriteRegW;

	logic        EnablePC, EnableD, FlushD, FlushE, FlushM;
	logic        halted;

	// ---------------------------------------------------------------- IF: fetch
	MUX2 PC_MUX (.d0(PCPlus4F), .d1(PCBranchM), .select(PCSrcM), .y(PCNextF));

	PROGRAM_COUNTER PGRMCTR
	(
	.clock(clock),
	.reset(cpu_reset),
	.enable(EnablePC),
	.pc_next(PCNextF),
	.pc(PCF),
	.ValidF(ValidF)
	);

	ADDER PC_PLUS_4 (.a(PCF), .b(32'd4), .sum(PCPlus4F));

	INSTRUCTION_MEMORY #(.INIT_FILE(PROGRAM_FILE)) INSTMEM
	(
	.clock(clock),
	.write_enable(load_instruction),
	.write_address(load_write_address),
	.write_data(load_word),
	.read_enable(EnablePC),
	.read_address(PCNextF[9:2]),
	.instruction(InstrF)
	);

	IF_ID IFID
	(
	.clock(clock),
	.reset(cpu_reset),
	.flush(FlushD),
	.enable(EnableD),
	.PCPlus4F(PCPlus4F),
	.InstrF(InstrF),
	.ValidF(ValidF),
	.ValidD(ValidD),
	.PCPlus4D(PCPlus4D),
	.InstrD(InstrD)
	);

	// ---------------------------------------------------------------- ID: decode and read the registers
	CONTROL CTRL
	(
	.Valid(ValidD),
	.Op(InstrD[31:26]),
	.Funct(InstrD[5:0]),
	.RegWrite(RegWriteD),
	.MemtoReg(MemtoRegD),
	.MemWrite(MemWriteD),
	.BranchEq(BranchEqD),
	.BranchNe(BranchNeD),
	.ALUSrc(ALUSrcD),
	.RegDst(RegDstD),
	.ALUControl(ALUControlD)
	);

	REGISTERS REGMEM
	(
	.clock(clock),
	.reset(cpu_reset),
	.register_write(RegWriteW),
	.read_register_one(InstrD[25:21]),
	.read_register_two(InstrD[20:16]),
	.write_register(WriteRegW),
	.write_data(ResultW),
	.read_data_one(RD1D),
	.read_data_two(RD2D)
	);

	SIGN_EXTEND SIGNEXT (.immediate(InstrD[15:0]), .extended(SignImmD));

	HAZARD_UNIT HAZARDS
	(
	.MemtoRegE(MemtoRegE),
	.RsD(InstrD[25:21]),
	.RtD(InstrD[20:16]),
	.RtE(RtE),
	.PCSrcM(PCSrcM),
	.EnablePC(EnablePC),
	.EnableD(EnableD),
	.FlushD(FlushD),
	.FlushE(FlushE),
	.FlushM(FlushM)
	);

	ID_EX IDEX
	(
	.clock(clock),
	.reset(cpu_reset),
	.flush(FlushE),
	.RegWriteD(RegWriteD), .MemtoRegD(MemtoRegD), .MemWriteD(MemWriteD), .BranchEqD(BranchEqD),
	.BranchNeD(BranchNeD), .ALUSrcD(ALUSrcD), .RegDstD(RegDstD), .ALUControlD(ALUControlD),
	.RD1D(RD1D), .RD2D(RD2D), .SignImmD(SignImmD), .PCPlus4D(PCPlus4D),
	.RsD(InstrD[25:21]), .RtD(InstrD[20:16]), .RdD(InstrD[15:11]),
	.RegWriteE(RegWriteE), .MemtoRegE(MemtoRegE), .MemWriteE(MemWriteE), .BranchEqE(BranchEqE),
	.BranchNeE(BranchNeE), .ALUSrcE(ALUSrcE), .RegDstE(RegDstE), .ALUControlE(ALUControlE),
	.RD1E(RD1E), .RD2E(RD2E), .SignImmE(SignImmE), .PCPlus4E(PCPlus4E),
	.RsE(RsE), .RtE(RtE), .RdE(RdE)
	);

	// ---------------------------------------------------------------- EX: execute
	FORWARDING_UNIT FORWARDING
	(
	.RsE(RsE),
	.RtE(RtE),
	.RegWriteM(RegWriteM),
	.RegWriteW(RegWriteW),
	.WriteRegM(WriteRegM),
	.WriteRegW(WriteRegW),
	.ForwardAE(ForwardAE),
	.ForwardBE(ForwardBE)
	);

	MUX3 FORWARD_A (.d0(RD1E), .d1(ResultW), .d2(ALUOutM), .select(ForwardAE), .y(SrcAE));
	MUX3 FORWARD_B (.d0(RD2E), .d1(ResultW), .d2(ALUOutM), .select(ForwardBE), .y(WriteDataE));

	MUX2 ALU_SOURCE_MUX (.d0(WriteDataE), .d1(SignImmE), .select(ALUSrcE), .y(SrcBE));

	MUX2 #(.WIDTH(5)) WRITE_REGISTER_MUX (.d0(RtE), .d1(RdE), .select(RegDstE), .y(WriteRegE));

	ALU ALUMOD
	(
	.SrcA(SrcAE),
	.SrcB(SrcBE),
	.ALUControl(ALUControlE),
	.ALUResult(ALUResultE),
	.Zero(ZeroE)
	);

	ADDER BRANCH_ADDER (.a({SignImmE[29:0], 2'b00}), .b(PCPlus4E), .sum(PCBranchE));

	EX_MEM EXMEM
	(
	.clock(clock),
	.reset(cpu_reset),
	.flush(FlushM),
	.RegWriteE(RegWriteE), .MemtoRegE(MemtoRegE), .MemWriteE(MemWriteE), .BranchEqE(BranchEqE),
	.BranchNeE(BranchNeE), .ZeroE(ZeroE),
	.ALUResultE(ALUResultE), .WriteDataE(WriteDataE), .PCBranchE(PCBranchE), .WriteRegE(WriteRegE),
	.RegWriteM(RegWriteM), .MemtoRegM(MemtoRegM), .MemWriteM(MemWriteM), .BranchEqM(BranchEqM),
	.BranchNeM(BranchNeM), .ZeroM(ZeroM),
	.ALUOutM(ALUOutM), .WriteDataM(WriteDataM), .PCBranchM(PCBranchM), .WriteRegM(WriteRegM)
	);

	// ---------------------------------------------------------------- MEM: data memory and branches
	logic [7:0]  view_address, port_b_address;
	logic [31:0] port_b_data;

	BRANCH_UNIT BRANCHES (.BranchEqM(BranchEqM), .BranchNeM(BranchNeM), .ZeroM(ZeroM), .PCSrcM(PCSrcM));

	MUX2 #(.WIDTH(8)) PORT_B_MUX (.d0(view_address), .d1(load_write_address), .select(load_mode), .y(port_b_address));

	DATA_MEMORY #(.INIT_FILE(DATA_FILE)) DATAMEM
	(
	.clock(clock),
	.a_write_enable(MemWriteM),
	.a_address(ALUOutM[9:2]),
	.a_write_data(WriteDataM),
	.a_read_data(ReadDataW),
	.b_write_enable(load_data),
	.b_address(port_b_address),
	.b_write_data(load_word),
	.b_read_data(port_b_data)
	);

	HALT_DETECT HALT
	(
	.clock(clock),
	.reset(cpu_reset),
	.immediateE(SignImmE[15:0]),
	.PCSrcM(PCSrcM),
	.halted(halted)
	);

	MEM_WB MEMWB
	(
	.clock(clock),
	.reset(cpu_reset),
	.RegWriteM(RegWriteM),
	.MemtoRegM(MemtoRegM),
	.ALUOutM(ALUOutM),
	.WriteRegM(WriteRegM),
	.RegWriteW(RegWriteW),
	.MemtoRegW(MemtoRegW),
	.ALUOutW(ALUOutW),
	.WriteRegW(WriteRegW)
	);

	// ---------------------------------------------------------------- WB: write back
	MUX2 RESULT_MUX (.d0(ALUOutW), .d1(ReadDataW), .select(MemtoRegW), .y(ResultW));

	// ---------------------------------------------------------------- results on the 7-segment displays
	logic            view_valid;
	logic [7:0]      view_index;
	logic [31:0]     view_value;
	logic [7:0][4:0] digit;

	RESULT_VIEWER VIEWER
	(
	.clock(clock),
	.reset(cpu_reset),
	.halted(halted),
	.next(view_next),
	.back(view_back),
	.memory_address(view_address),
	.memory_data(port_b_data),
	.valid(view_valid),
	.index(view_index),
	.value(view_value)
	);

	DISPLAY_CONTROL DISPLAY
	(
	.clock(clock),
	.load_mode(load_mode),
	.select_data(option),
	.lower(lower),
	.load_address(load_address),
	.switches(switches[15:0]),
	.valid(view_valid),
	.show_upper(option),
	.index(view_index),
	.value(view_value),
	.digit(digit)
	);

	SEVEN_SEGMENT DIGIT0 (.code(digit[0]), .segments(HEX0));
	SEVEN_SEGMENT DIGIT1 (.code(digit[1]), .segments(HEX1));
	SEVEN_SEGMENT DIGIT2 (.code(digit[2]), .segments(HEX2));
	SEVEN_SEGMENT DIGIT3 (.code(digit[3]), .segments(HEX3));
	SEVEN_SEGMENT DIGIT4 (.code(digit[4]), .segments(HEX4));
	SEVEN_SEGMENT DIGIT5 (.code(digit[5]), .segments(HEX5));
	SEVEN_SEGMENT DIGIT6 (.code(digit[6]), .segments(HEX6));
	SEVEN_SEGMENT DIGIT7 (.code(digit[7]), .segments(HEX7));

	// the switches, and green: 0 finished, 1 loading, 2 lower half next, 8 clock running
	assign LEDR = switches;
	assign LEDG = {locked, 5'd0, load_mode && lower, load_mode, halted};

endmodule
