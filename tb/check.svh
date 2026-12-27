// Included inside each testbench. CHECK counts a mismatch and prints the first
// ones. FINISH prints the line that tools/run_tests.py looks for.
int checks = 0;
int errors = 0;

// The arguments have unusual names because Icarus also replaces them inside strings.
`define CHECK(ACTUAL_, EXPECTED_, WHAT_) \
	begin \
		checks++; \
		if((ACTUAL_) !== (EXPECTED_)) \
		begin \
			errors++; \
			if(errors <= 10) \
				$display("%0t: %s: expected %h, got %h", $time, WHAT_, EXPECTED_, ACTUAL_); \
		end \
	end

`define FINISH \
	begin \
		if(errors == 0) $display("PASS: %0d checks", checks); \
		else $display("FAIL: %0d of %0d checks", errors, checks); \
		$finish; \
	end
