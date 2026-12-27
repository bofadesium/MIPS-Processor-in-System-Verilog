// Gives one button two jobs: write while loading, read while running.
module BUTTON_CONTROL
(
	input  logic clock, reset, wr_en, btn,
	output logic r_en, w_en
);

	typedef enum logic [1:0] {WAITING, WRITE, READ} stateType;

	stateType presentState, nextState;

	always_ff @(posedge clock)
	begin
		if(reset)
			presentState <= WAITING;
		else
			presentState <= nextState;
	end

	always_comb
	begin
		nextState = WAITING;
		if(presentState == WAITING && btn)
		begin
			if(wr_en)
				nextState = WRITE;
			else
				nextState = READ;
		end
	end

	assign r_en = (presentState == READ);
	assign w_en = (presentState == WRITE);

endmodule
