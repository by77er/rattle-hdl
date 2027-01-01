// Reads the machine's line the way a serial port's reader would, and prints the letters it carried. The line starts
// low, as a part without a reset does, so the reader waits for it to be idle before it looks for a start bit.
`timescale 1ns/1ps
module machine_tb;
  parameter PERIOD = 2;
  parameter CLOCKS = 2000;

  logic clock = 0;
  logic reset = 1;
  wire [0:0] line, idle, room;
  machine dut (.clock(clock), .reset(reset), .line(line), .idle(idle), .room(room));

  integer i;
  integer k;
  reg [7:0] letter;
  reg seen_idle;

  always #5 clock = ~clock;

  task step;
    begin
      @(posedge clock);
      #1 i = i + 1;
    end
  endtask

  initial begin
    i = 0;
    seen_idle = 0;
    step;
    step;
    #1 reset = 0;
    $write("the line said: ");
    while (i < CLOCKS) begin
      step;
      if (line == 1'b1) begin
        seen_idle = 1;
      end else if (seen_idle) begin
        for (k = 0; k < 8; k = k + 1) begin
          repeat (PERIOD) step;
          letter[k] = line;
        end
        repeat (PERIOD) step;
        if ((letter >= 8'd32 && letter < 8'd127) || letter == 8'd10) begin
          $write("%c", letter);
        end
      end
    end
    $write("\n");
    $finish;
  end
endmodule
