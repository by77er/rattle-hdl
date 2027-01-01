// Runs one test of riscv-tests on the deeper core as the tools outside see it. The core answers in the last word of its
// memory: 1 is passed, 2 is failed, and x3 holds the number of the check that failed.
`timescale 1ns/1ps
module deep_tb;
  parameter CLOCKS = 40000;
  parameter LAST = 4095;

  logic clock = 0;
  logic reset = 1;
  wire [31:0] place;
  wire [0:0] retiring;
  deep dut (.clock(clock), .reset(reset), .place(place), .retiring(retiring));

  integer i;
  reg [31:0] said;

  always #5 clock = ~clock;

  initial begin
    @(posedge clock);
    @(posedge clock);
    #1 reset = 0;
    said = 0;
    i = 0;
    while (i < CLOCKS && said == 0) begin
      @(posedge clock);
      #1 said = dut.ram_0[LAST];
      i = i + 1;
    end
    if (said == 1) begin
      $display("passed, in %0d clocks", i);
    end else if (said == 2) begin
      $display("failed check %0d, after %0d clocks", dut.regs_1[3], i);
    end else begin
      $display("no answer in %0d clocks; it stopped at %0d", CLOCKS, place);
    end
    $finish;
  end
endmodule
