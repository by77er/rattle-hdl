// Checks the UART against the serial protocol, without its source: a sender and a receiver of this file's own, with
// other clocks than the UART's, and scoreboards for both ways.
//
// PERIOD is the UART's own; OTHER is how long this file's sender holds a bit, which may differ by a few percent.
module uart_tb;
  parameter int PERIOD = 16;
  parameter int OTHER = 16;
  parameter int WORDS = 400;

  logic clock = 0, reset = 1;
  logic line_in = 1, gives = 0, takes = 0;
  logic [7:0] word = 0;
  logic line_out, room, ready, broken, lost;
  logic [7:0] received;

  uart dut (.clock, .reset, .line_in, .gives, .word, .takes, .line_out, .room, .ready, .received, .broken, .lost);
  always #5 clock = ~clock;

  byte unsigned to_line [$], from_line [$];
  int sent = 0, heard = 0, full = 0, empty = 0, breaks = 0, stop_errors = 0;

  // Gives words in bursts, so that the queue fills up and runs empty.
  initial begin
    repeat (3) @(negedge clock);
    reset = 0;
    while (sent < WORDS) begin
      @(negedge clock);
      gives = ($urandom_range(PERIOD * 9) < (sent / 40 % 2 == 0 ? PERIOD * 8 : 1));
      word = 8'($urandom);
      #1;
      if (gives && room) begin to_line.push_back(word); sent++; end
      if (gives && !room) full++;
    end
    @(negedge clock);
    gives = 0;
  end

  // Listens to the line out: looks at the middle of each bit, by its own count of the clocks.
  int got_out = 0;
  initial begin
    byte unsigned w;
    @(negedge reset);
    forever begin
      @(negedge line_out);
      repeat (PERIOD / 2) @(posedge clock);
      if (line_out !== 0) begin $display("FAIL: a start bit that is too short"); $fatal(1); end
      for (int i = 0; i < 8; i++) begin repeat (PERIOD) @(posedge clock); w[i] = line_out; end
      repeat (PERIOD) @(posedge clock);
      if (line_out !== 1) begin $display("FAIL: no stop bit"); $fatal(1); end
      if (to_line.size() == 0) begin $display("FAIL: sent %0h, which it was not given", w); $fatal(1); end
      if (w !== to_line[0]) begin $display("FAIL: sent %0h, not %0h", w, to_line[0]); $fatal(1); end
      void'(to_line.pop_front());
      got_out++;
    end
  end

  // Sends words on the line in, each bit for OTHER clocks, with gaps of any length, also none, and now and then a word
  // with a 0 where it should end, and glitches that are too short to be a start bit.
  int sent_in = 0;
  task automatic bit_for(input logic level, input int clocks);
    line_in = level;
    repeat (clocks) @(negedge clock);
  endtask
  initial begin
    byte unsigned w;
    int wait_for;
    @(negedge reset);
    for (int n = 0; n < WORDS; n++) begin
      w = 8'($urandom);
      wait_for = $urandom_range(9);
      #wait_for;
      bit_for(0, OTHER);
      for (int i = 0; i < 8; i++) bit_for(w[i], OTHER);
      if ($urandom_range(19) == 0) begin
        bit_for(0, OTHER); stop_errors++;
        bit_for(1, OTHER * 2);
      end else begin
        from_line.push_back(w); sent_in++;
        bit_for(1, OTHER);
        if ($urandom_range(3) == 0) bit_for(1, $urandom_range(OTHER * 3));
      end
      if ($urandom_range(9) == 0) begin bit_for(1, OTHER); bit_for(0, PERIOD / 4); bit_for(1, OTHER); end
    end
  end

  // Takes the received words, slowly for a while, so that some wait.
  always @(negedge clock) begin
    takes = ($urandom_range(PERIOD * 8) == 0) || heard % 64 < 32;
    #1;
    if (takes && ready) begin
      if (from_line.size() == 0) begin $display("FAIL: received %0h, which nobody sent", received); $fatal(1); end
      if (received !== from_line[0]) begin $display("FAIL: received %0h, not %0h", received, from_line[0]); $fatal(1); end
      void'(from_line.pop_front());
      heard++;
    end
    if (takes && !ready) empty++;
    if (!reset && broken) breaks++;
    if (!reset && lost) begin $display("FAIL: lost a word"); $fatal(1); end
  end

  initial begin
    wait (sent == WORDS && sent_in + stop_errors == WORDS);
    repeat (PERIOD * 11 * 24) @(posedge clock);
    if (to_line.size() != 0 || from_line.size() != 0 || got_out != WORDS || heard != sent_in || breaks != stop_errors) begin
      $display("FAIL: %0d words not sent, %0d not received, %0d breaks seen of %0d", to_line.size(), from_line.size(), breaks, stop_errors);
      $fatal(1);
    end
    $display("ok: %0d words sent, %0d received, %0d broken ones seen, %0d clocks with a full queue", got_out, heard, breaks, full);
    $finish;
  end
endmodule
