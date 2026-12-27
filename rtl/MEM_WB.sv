// MEM/WB pipeline register. The result is formed in MEM and registered here.
module MEM_WB
(
	input  logic        clock, reset,

	input  logic        RegWriteM,
	input  logic [31:0] ResultM,
	input  logic [4:0]  WriteRegM,

	output logic        RegWriteW,
	output logic [31:0] ResultW,
	output logic [4:0]  WriteRegW
);

	always_ff @(posedge clock)
	begin
		if(reset)
			RegWriteW <= 1'b0;
		else
			RegWriteW <= RegWriteM;

		ResultW   <= ResultM;
		WriteRegW <= WriteRegM;
	end

endmodule
