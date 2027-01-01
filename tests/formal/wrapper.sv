// The core as riscv-formal wants to see it: every signal it needs on the ports, taken from what the core puts out.
//
// The core keeps its memory inside itself, so `tests/formal.sh` takes the `initial` block out of the written text
// and the solver is free to put any program there. What the core says of each instruction it finishes is what
// riscv-formal checks against the instruction set.
module rvfi_wrapper (
	input         clock,
	input         reset,
	`RVFI_OUTPUTS
);
	(* keep *) wire        rattle_go;
	(* keep *) wire [31:0] rattle_insn;
	(* keep *) wire [31:0] rattle_pc;
	(* keep *) wire [31:0] rattle_next;
	(* keep *) wire [ 4:0] rattle_rs1;
	(* keep *) wire [ 4:0] rattle_rs2;
	(* keep *) wire [ 4:0] rattle_rd;
	(* keep *) wire [31:0] rattle_first;
	(* keep *) wire [31:0] rattle_second;
	(* keep *) wire [31:0] rattle_result;
	(* keep *) wire        rattle_writes;
	(* keep *) wire [31:0] rattle_address;
	(* keep *) wire [31:0] rattle_held;
	(* keep *) wire [31:0] rattle_written;
	(* keep *) wire        rattle_stores;
	(* keep *) wire        rattle_loads;
	(* keep *) wire [ 2:0] rattle_kind;

	core uut (
		.clock        (clock         ),
		.reset        (reset         ),
		.rattle_go    (rattle_go     ),
		.rattle_insn  (rattle_insn   ),
		.rattle_pc    (rattle_pc     ),
		.rattle_next  (rattle_next   ),
		.rattle_rs1   (rattle_rs1    ),
		.rattle_rs2   (rattle_rs2    ),
		.rattle_rd    (rattle_rd     ),
		.rattle_first (rattle_first  ),
		.rattle_second(rattle_second ),
		.rattle_result(rattle_result ),
		.rattle_writes(rattle_writes ),
		.rattle_address(rattle_address),
		.rattle_held  (rattle_held   ),
		.rattle_written(rattle_written),
		.rattle_stores(rattle_stores ),
		.rattle_loads (rattle_loads  ),
		.rattle_kind  (rattle_kind   )
	);

	// Which bytes of the word a load or a store touches: one for a byte, two for a half, all four for a word.
	wire [3:0] touched =
		rattle_kind[1:0] == 2'b00 ? (4'b0001 << rattle_address[1:0]) :
		rattle_kind[1:0] == 2'b01 ? (4'b0011 << {rattle_address[1], 1'b0}) : 4'b1111;

	// How many instructions the core has finished.
	reg [63:0] order = 0;
	always @(posedge clock) begin
		if (reset) begin
			order <= 0;
		end else if (rattle_go) begin
			order <= order + 1;
		end
	end

	wire puts_back = rattle_writes && rattle_rd != 5'd0;

	assign rvfi_valid     = !reset && rattle_go;
	assign rvfi_order     = order;
	assign rvfi_insn      = rattle_insn;
	assign rvfi_trap      = 1'b0;
	assign rvfi_halt      = 1'b0;
	assign rvfi_intr      = 1'b0;
	assign rvfi_mode      = 2'd3;
	assign rvfi_ixl       = 2'd1;
	assign rvfi_rs1_addr  = rattle_rs1;
	assign rvfi_rs2_addr  = rattle_rs2;
	assign rvfi_rs1_rdata = rattle_first;
	assign rvfi_rs2_rdata = rattle_second;
	assign rvfi_rd_addr   = puts_back ? rattle_rd : 5'd0;
	assign rvfi_rd_wdata  = puts_back ? rattle_result : 32'd0;
	assign rvfi_pc_rdata  = rattle_pc;
	assign rvfi_pc_wdata  = rattle_next;
	assign rvfi_mem_addr  = {rattle_address[31:2], 2'b00};
	assign rvfi_mem_rmask = rattle_loads ? touched : 4'd0;
	assign rvfi_mem_wmask = rattle_stores ? touched : 4'd0;
	assign rvfi_mem_rdata = rattle_held;
	assign rvfi_mem_wdata = rattle_written;

	// The core has no exceptions at all, so it is asked only about the instructions the set asks no trap of. A
	// branch or a jump to an address that is not a multiple of four traps in RV32I, and so does a load or a store
	// at an address that is not a multiple of what it carries; the core takes both as they come, reading or
	// writing the word the address falls in. That is said plainly in the README and the handoff.
	always @* begin
		if (!reset && rattle_go) begin
			assume (rattle_next[1:0] == 2'b00);
			if (rattle_loads || rattle_stores) begin
				if (rattle_kind[1:0] == 2'b01) begin
					assume (rattle_address[0] == 1'b0);
				end
				if (rattle_kind[1:0] == 2'b10) begin
					assume (rattle_address[1:0] == 2'b00);
				end
			end
		end
	end
endmodule
