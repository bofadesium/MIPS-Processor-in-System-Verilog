// Load-use hazard: lw has its data too late for the next instruction, so that
// one waits a cycle in ID. A taken branch wins over a stall, because the
// instructions behind it are thrown away.
module HAZARD_UNIT
(
	input  logic       MemtoRegE,
	input  logic [4:0] RsD, RtD, RtE,
	input  logic       PCSrcM,

	output logic       EnablePC, EnableD, // low: hold
	output logic       FlushD, FlushE, FlushM
);

	logic load_use;

	assign load_use = MemtoRegE && RtE != 5'd0 && (RtE == RsD || RtE == RtD);

	assign EnablePC = !load_use || PCSrcM;
	assign EnableD  = !load_use;
	assign FlushD   = PCSrcM;
	assign FlushE   = PCSrcM || load_use;
	assign FlushM   = PCSrcM;

endmodule
