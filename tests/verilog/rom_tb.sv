// Reads a memory that starts with known words, then writes one of them over and reads it back.
module rom_tb;
  logic clock = 0, reset = 1, store = 0;
  logic [1:0] address = 0;
  logic [7:0] word = 0, value;
  int checks = 0;
  logic [7:0] first [0:3];
  rom dut (.clock, .reset, .address, .store, .word, .value);
  always #5 clock = ~clock;
  initial begin
    first[0] = 11; first[1] = 22; first[2] = 33; first[3] = 44;
    @(posedge clock); #1;
    reset = 0;
    for (int i = 0; i < 4; i++) begin
      address = i[1:0]; #1;
      if (value !== first[i]) begin $display("FAIL: word %0d is %0d, not %0d", i, value, first[i]); $fatal(1); end
      checks++;
    end
    // A write lands on the next clock, and the other words keep what they started with.
    address = 1; word = 99; store = 1;
    @(posedge clock); #1;
    store = 0; #1;
    if (value !== 8'd99) begin $display("FAIL: the written word is %0d, not 99", value); $fatal(1); end
    checks++;
    for (int i = 0; i < 4; i++) begin
      if (i != 1) begin
        address = i[1:0]; #1;
        if (value !== first[i]) begin $display("FAIL: word %0d is %0d, not %0d", i, value, first[i]); $fatal(1); end
        checks++;
      end
    end
    $display("the memory starts with its words: %0d checks passed", checks);
    $finish;
  end
endmodule
