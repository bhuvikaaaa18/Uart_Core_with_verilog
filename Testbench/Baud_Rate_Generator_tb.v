`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company:
// Engineer: Bhuvika
// Module Name: Baud_Rate_Generator_tb
// Description:
// Self-checking testbench. Measures the average tick rate at every
// baud_sel value, changing baud_sel without a reset in between.
//////////////////////////////////////////////////////////////////////////////////

module Baud_Rate_Generator_tb;
parameter CLK_FREQ = 100_000_000;

reg clk;
reg reset;
reg [2:0] baud_sel;
wire baud_tick;
wire sample_tick;

integer errors;
integer checks;
integer sel;
integer clocks;
integer baud_ticks;
integer sample_ticks;

// Baud rate for each baud_sel value
function integer baud_of;
    input [2:0] sel;
    case(sel)
        3'd0: baud_of = 9600;
        3'd1: baud_of = 19200;
        3'd2: baud_of = 38400;
        3'd3: baud_of = 57600;
        3'd4: baud_of = 115200;
        3'd5: baud_of = 230400;
        3'd6: baud_of = 460800;
        default: baud_of = 921600;
    endcase
endfunction

task finish_test;
begin
    $display("-------------------------------------------");
    if(errors == 0)
        $display("ALL TESTS PASSED (%0d checks)", checks);
    else
        $display("TESTS FAILED (%0d of %0d checks)", errors, checks);
    $finish;
end
endtask

Baud_Rate_Generator #(
    .CLK_FREQ(CLK_FREQ),
    .OVERSAMPLE(16)
) UUT (
    .clk(clk),
    .reset(reset),
    .baud_sel(baud_sel),
    .baud_tick(baud_tick),
    .sample_tick(sample_tick)
);

// 100 MHz Clock
initial clk = 1'b0;
always #5 clk = ~clk;

// Count ticks for 32 bit periods, allowing for start-up and rounding.
// Both values are divided by 100 first so the product fits in 32 bits.
task check_rate;
    input [2:0] new_sel;
begin
    @(negedge clk);
    baud_sel     = new_sel;
    baud_ticks   = 0;
    sample_ticks = 0;
    repeat(2) @(negedge clk);
    for(clocks = 0; clocks < ((CLK_FREQ / 100) * 32) / (baud_of(new_sel) / 100); clocks = clocks + 1)
    begin
        @(negedge clk);
        if(baud_tick)   baud_ticks   = baud_ticks + 1;
        if(sample_tick) sample_ticks = sample_ticks + 1;
    end
    checks = checks + 1;
    if(baud_ticks < 31 || baud_ticks > 33 ||
       sample_ticks < 510 || sample_ticks > 514)
    begin
        errors = errors + 1;
        $display("FAIL %0d baud: baud ticks=%0d (want 32) sample ticks=%0d (want 512)",
                 baud_of(new_sel), baud_ticks, sample_ticks);
    end
    else
        $display("PASS %0d baud", baud_of(new_sel));
end
endtask

initial
begin
    errors   = 0;
    checks   = 0;
    baud_sel = 3'd0;
    reset    = 1'b1;
    repeat(5) @(negedge clk);
    reset = 1'b0;
    for(sel = 0; sel < 8; sel = sel + 1)
        check_rate(sel[2:0]);
    check_rate(3'd0);          // Back down to the slowest rate
    finish_test;
end
endmodule
