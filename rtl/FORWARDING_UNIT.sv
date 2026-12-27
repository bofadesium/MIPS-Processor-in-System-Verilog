// EX stage: takes an operand from a later stage when the register file does
// not have the newest value yet. MEM is newer than WB, so it wins.
module FORWARDING_UNIT
(
	input  logic [4:0] RsE, RtE,
	input  logic       RegWriteM, RegWriteW,
	input  logic [4:0] WriteRegM, WriteRegW,

	output logic [1:0] ForwardAE, ForwardBE // 0: register file, 1: ResultW, 2: ALUOutM
);

	always_comb
	begin
		if(RegWriteM && WriteRegM != 5'd0 && WriteRegM == RsE)
			ForwardAE = 2'd2;
		else if(RegWriteW && WriteRegW != 5'd0 && WriteRegW == RsE)
			ForwardAE = 2'd1;
		else
			ForwardAE = 2'd0;

		if(RegWriteM && WriteRegM != 5'd0 && WriteRegM == RtE)
			ForwardBE = 2'd2;
		else if(RegWriteW && WriteRegW != 5'd0 && WriteRegW == RtE)
			ForwardBE = 2'd1;
		else
			ForwardBE = 2'd0;
	end

endmodule
