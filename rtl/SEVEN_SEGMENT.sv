// The DE2-115 digits are common anode: 0 lights a segment. Bit 0 is segment 0
// (top) and bit 6 is segment 6 (middle).
module SEVEN_SEGMENT
(
	input  logic [4:0] code,
	output logic [6:0] segments
);

	always_comb
		case(code)
			5'h00: segments = 7'b1000000;
			5'h01: segments = 7'b1111001; // also I
			5'h02: segments = 7'b0100100;
			5'h03: segments = 7'b0110000;
			5'h04: segments = 7'b0011001;
			5'h05: segments = 7'b0010010;
			5'h06: segments = 7'b0000010;
			5'h07: segments = 7'b1111000;
			5'h08: segments = 7'b0000000;
			5'h09: segments = 7'b0010000;
			5'h0A: segments = 7'b0001000;
			5'h0B: segments = 7'b0000011;
			5'h0C: segments = 7'b1000110;
			5'h0D: segments = 7'b0100001;
			5'h0E: segments = 7'b0000110;
			5'h0F: segments = 7'b0001110;
			5'h11: segments = 7'b0111111; // -
			5'h12: segments = 7'b0001001; // H
			5'h13: segments = 7'b1000111; // L
			default: segments = 7'b1111111; // blank
		endcase

endmodule
