// MEM stage: decides whether the branch is taken (the AND gate in the diagram,
// plus bne).
module BRANCH_UNIT
(
	input  logic BranchEqM, BranchNeM, ZeroM,
	output logic PCSrcM
);

	assign PCSrcM = (BranchEqM && ZeroM) || (BranchNeM && !ZeroM);

endmodule
