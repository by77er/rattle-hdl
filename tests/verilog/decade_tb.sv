// Compares the decade counter with a count kept by hand, on random enables and resets.
module decade_tb;
  logic clock = 0, reset = 1, enable = 0;
  logic [3:0] value;
  int expected = 0, checks = 0, wraps = 0;
  decade dut (.clock, .reset, .enable, .value);
  always #5 clock = ~clock;
  initial begin
    @(posedge clock); #1;
    for (int i = 0; i < 20000; i++) begin
      reset = ($urandom_range(199) == 0);
      enable = $urandom_range(3) != 0;
      #1;
      if (int'(value) != expected) begin $display("FAIL at %0d: %0d, not %0d", i, value, expected); $fatal(1); end
      checks++;
      @(posedge clock); #1;
      if (reset) expected = 0;
      else if (enable) begin
        if (expected == 9) wraps++;
        expected = (expected == 9) ? 0 : expected + 1;
      end
    end
    $display("ok: %0d checks, %0d wraps", checks, wraps);
    $finish;
  end
endmodule
