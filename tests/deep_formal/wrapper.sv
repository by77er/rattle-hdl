// The deeper core as riscv-formal wants to see it. The core is five stages deep, so what riscv-formal asks about
// one instruction is spread over three of them: the writeback stage says which instruction is retiring and what it
// writes, the memory stage says what it touched, and execute says what it read and where it sends the core.
//
// The three boundaries behind the front of the core move every clock, whatever the core is doing: a stall holds
// the pc and the two front boundaries only, and a flush puts bubbles into them. So what execute said two clocks
// ago, and what the memory stage said one clock ago, belong to the instruction retiring now, and a plain shift
// register lines them up. Nothing here repeats the core's stalling or flushing; if it had to, this wrapper could
// not be trusted.
//
// The core keeps its memory inside itself, so `tests/deep_formal.sh` takes the `initial` block out of the written
// text and the solver is free to put any program there.
module rvfi_wrapper (
	input         clock,
	input         reset,
	`RVFI_OUTPUTS
);
	// The instruction that is retiring, at the writeback stage.
	(* keep *) wire        rattle_valid;
	(* keep *) wire [31:0] rattle_insn;
	(* keep *) wire [31:0] rattle_pc;
	(* keep *) wire [ 4:0] rattle_rd;
	(* keep *) wire        rattle_writes;
	(* keep *) wire [31:0] rattle_value;
	// What the memory stage is doing, which is one instruction ahead.
	(* keep *) wire [31:0] rattle_address;
	(* keep *) wire [31:0] rattle_written;
	(* keep *) wire [ 3:0] rattle_strobe;
	(* keep *) wire        rattle_loads;
	(* keep *) wire        rattle_stores;
	(* keep *) wire [31:0] rattle_held;
	// What execute is working out, which is two ahead.
	(* keep *) wire [31:0] rattle_first;
	(* keep *) wire [31:0] rattle_second;
	(* keep *) wire [31:0] rattle_next;

	deep uut (
		.clock         (clock         ),
		.reset         (reset         ),
		.rattle_valid  (rattle_valid  ),
		.rattle_insn   (rattle_insn   ),
		.rattle_pc     (rattle_pc     ),
		.rattle_rd     (rattle_rd     ),
		.rattle_writes (rattle_writes ),
		.rattle_value  (rattle_value  ),
		.rattle_address(rattle_address),
		.rattle_written(rattle_written),
		.rattle_strobe (rattle_strobe ),
		.rattle_loads  (rattle_loads  ),
		.rattle_stores (rattle_stores ),
		.rattle_held   (rattle_held   ),
		.rattle_first  (rattle_first  ),
		.rattle_second (rattle_second ),
		.rattle_next   (rattle_next   )
	);

	// Execute's word, two clocks back, and the memory stage's, one clock back.
	reg [31:0] first_m, first_w, second_m, second_w, next_m, next_w;
	reg [31:0] address_w, written_w, held_w;
	reg        loads_w, stores_w;

	always @(posedge clock) begin
		first_m   <= rattle_first;
		second_m  <= rattle_second;
		next_m    <= rattle_next;
		first_w   <= first_m;
		second_w  <= second_m;
		next_w    <= next_m;
		address_w <= rattle_address;
		written_w <= rattle_written;
		held_w    <= rattle_held;
		loads_w   <= rattle_loads;
		stores_w  <= rattle_stores;
	end

	// How many instructions the core has finished.
	reg [63:0] order = 0;
	always @(posedge clock) begin
		if (reset) begin
			order <= 0;
		end else if (rattle_valid) begin
			order <= order + 1;
		end
	end

	// Which bytes of the word this load or store touches. The core's own strobe is a store's, and a load that
	// carries an unsigned byte or half has its own codes, so the width is worked out again here from the
	// instruction that is retiring.
	wire [2:0] width = rattle_insn[14:12];
	wire [3:0] touched =
		(width[1:0] == 2'b00) ? (4'b0001 << address_w[1:0]) :
		(width[1:0] == 2'b01) ? (4'b0011 << {address_w[1], 1'b0}) : 4'b1111;

	wire puts_back = rattle_writes && rattle_rd != 5'd0;

	assign rvfi_valid     = !reset && rattle_valid;
	assign rvfi_order     = order;
	assign rvfi_insn      = rattle_insn;
	assign rvfi_trap      = 1'b0;
	assign rvfi_halt      = 1'b0;
	assign rvfi_intr      = 1'b0;
	assign rvfi_mode      = 2'd3;
	assign rvfi_ixl       = 2'd1;
	assign rvfi_rs1_addr  = rattle_insn[19:15];
	assign rvfi_rs2_addr  = rattle_insn[24:20];
	assign rvfi_rs1_rdata = first_w;
	assign rvfi_rs2_rdata = second_w;
	assign rvfi_rd_addr   = puts_back ? rattle_rd : 5'd0;
	assign rvfi_rd_wdata  = puts_back ? rattle_value : 32'd0;
	assign rvfi_pc_rdata  = rattle_pc;
	assign rvfi_pc_wdata  = next_w;
	assign rvfi_mem_addr  = {address_w[31:2], 2'b00};
	assign rvfi_mem_rmask = loads_w ? touched : 4'd0;
	assign rvfi_mem_wmask = stores_w ? touched : 4'd0;
	assign rvfi_mem_rdata = held_w;
	assign rvfi_mem_wdata = written_w;

	// The core has no exceptions at all, so it is asked only about the instructions the set asks no trap of, as
	// the two-stage core is: a branch or a jump to an address that is not a multiple of four traps in RV32I, and
	// so does a load or a store at an address that is not a multiple of what it carries. The core takes both as
	// they come.
	always @* begin
		if (!reset && rattle_valid) begin
			assume (next_w[1:0] == 2'b00);
			if (loads_w || stores_w) begin
				if (width[1:0] == 2'b01) begin
					assume (address_w[0] == 1'b0);
				end
				if (width[1:0] == 2'b10) begin
					assume (address_w[1:0] == 2'b00);
				end
			end
		end
	end
endmodule
