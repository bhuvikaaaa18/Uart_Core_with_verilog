`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company:
// Engineer: Bhuvika
// Module Name: UART_RX_tb
// Description:
// Self-checking testbench for Configurable UART Receiver.
// Drives rx with ideal bit times, independent of sample_tick, so baud
// rate errors inside the core are detected.
//////////////////////////////////////////////////////////////////////////////////

module UART_RX_tb;
parameter DATA_WIDTH = 8;
parameter CLK_FREQ   = 100_000_000;
localparam [2:0] BITS_8 = 3'd0;   // data_bits is 3 bits wide: 0 selects 8 bits

reg clk;
reg reset;
reg rx;
reg [2:0] baud_sel;
reg [2:0] data_bits;
reg [1:0] parity_type;
reg stop_bits;
wire baud_tick;
wire sample_tick;
wire [DATA_WIDTH-1:0] rx_data;
wire rx_done;
wire busy;
wire parity_error;
wire framing_error;

integer errors;
integer checks;
integer done_count;
reg [7:0] got_data;
reg got_parity_error;
reg got_framing_error;
real bit_time;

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

// CLOCK GENERATION (100 MHz)
initial clk = 1'b0;
always #5 clk = ~clk;

Baud_Rate_Generator #(.CLK_FREQ(CLK_FREQ)) BRG
(
    .clk(clk),
    .reset(reset),
    .baud_sel(baud_sel),
    .baud_tick(baud_tick),
    .sample_tick(sample_tick)
);

UART_RX #(.DATA_WIDTH(DATA_WIDTH)) DUT
(
    .clk(clk),
    .reset(reset),
    .sample_tick(sample_tick),
    .rx(rx),
    .data_bits(data_bits),
    .parity_type(parity_type),
    .stop_bits(stop_bits),
    .rx_data(rx_data),
    .rx_done(rx_done),
    .busy(busy),
    .parity_error(parity_error),
    .framing_error(framing_error)
);

// rx_done and the error flags last one clock and arrive in the middle of the
// stop bit, so capture them here instead of waiting for them after the frame.
always @(negedge clk)
    if(rx_done)
    begin
        done_count        = done_count + 1;
        got_data          = rx_data;
        got_parity_error  = parity_error;
        got_framing_error = framing_error;
    end

task send_and_check_frame;
    input [7:0] payload;
    input [2:0] cfg_data_bits;
    input [1:0] cfg_parity_type;
    input cfg_stop_bits;
    input bad_parity;
    input bad_stop;
    integer bit_count;
    integer i;
    reg parity;
    reg [7:0] expected;
    reg ok;
begin
    data_bits   = cfg_data_bits;
    parity_type = cfg_parity_type;
    stop_bits   = cfg_stop_bits;
    bit_time    = 1.0e9 / baud_of(baud_sel);
    bit_count   = (cfg_data_bits == BITS_8) ? 8 : cfg_data_bits;
    expected    = payload & (8'hFF >> (8 - bit_count));
    parity      = (cfg_parity_type == 2'b10) ^ (^expected) ^ bad_parity;
    done_count  = 0;

    rx = 1'b0;                              // Start bit
    #(bit_time);
    for(i = 0; i < bit_count; i = i + 1)    // Data, LSB first
    begin
        rx = payload[i];
        #(bit_time);
    end
    if(cfg_parity_type != 2'b00)
    begin
        rx = parity;
        #(bit_time);
    end
    rx = ~bad_stop;                         // Stop bit(s)
    #(bit_time);
    rx = 1'b1;
    if(cfg_stop_bits) #(bit_time);
    if(bad_stop)      #(bit_time);          // Let the line return to idle

    ok = (done_count == 1 && got_data === expected &&
          got_parity_error === bad_parity && got_framing_error === bad_stop);
    checks = checks + 1;
    if(!ok) errors = errors + 1;
    $display("%0s baud=%0d bits=%0d parity=%b two_stop=%b sent=%h got=%h frames=%0d pe=%b fe=%b",
             ok ? "PASS" : "FAIL", baud_of(baud_sel), bit_count, cfg_parity_type,
             cfg_stop_bits, expected, got_data, done_count,
             got_parity_error, got_framing_error);
end
endtask

integer b;
integer d;
integer p;
integer s;

initial
begin
    errors      = 0;
    checks      = 0;
    done_count  = 0;
    reset       = 1'b1;
    rx          = 1'b1;        // UART Line Idle
    baud_sel    = 3'd4;        // 115200 Baud
    data_bits   = BITS_8;
    parity_type = 2'b00;
    stop_bits   = 1'b0;
    repeat(10) @(negedge clk);
    reset = 1'b0;
    repeat(10) @(negedge clk);

    // Every data length, parity and stop bit setting, sent back to back.
    // Starting with 8 bits shows any old bits left in the shorter frames.
    for(d = 8; d >= 5; d = d - 1)
        for(p = 0; p < 3; p = p + 1)
            for(s = 0; s < 2; s = s + 1)
            begin
                send_and_check_frame(8'hFF, BITS_8, 2'b00, 1'b0, 1'b0, 1'b0);
                send_and_check_frame(8'h41, d[2:0], p[1:0], s[0], 1'b0, 1'b0);
            end

    // Error injection, each followed by a good frame
    send_and_check_frame(8'hA5, BITS_8, 2'b01, 1'b0, 1'b1, 1'b0);
    send_and_check_frame(8'hA5, BITS_8, 2'b10, 1'b0, 1'b1, 1'b0);
    send_and_check_frame(8'h55, BITS_8, 2'b00, 1'b0, 1'b0, 1'b1);
    send_and_check_frame(8'h55, BITS_8, 2'b00, 1'b1, 1'b0, 1'b1);
    send_and_check_frame(8'h3C, BITS_8, 2'b01, 1'b0, 1'b0, 1'b0);

    // A short low glitch must not be taken as a frame
    done_count = 0;
    rx = 1'b0;
    #(bit_time / 4);
    rx = 1'b1;
    #(bit_time * 12);
    checks = checks + 1;
    if(done_count != 0)
    begin
        errors = errors + 1;
        $display("FAIL glitch received as a frame");
    end
    else
        $display("PASS glitch rejected");

    // Every baud rate, changed without a reset, with the longest frame
    for(b = 0; b < 8; b = b + 1)
    begin
        baud_sel = b[2:0];
        repeat(5) @(negedge clk);
        send_and_check_frame(8'h35, BITS_8, 2'b01, 1'b1, 1'b0, 1'b0);
        send_and_check_frame(8'hCA, BITS_8, 2'b10, 1'b1, 1'b0, 1'b0);
    end
    finish_test;
end

// Timeout
initial
begin
    #30_000_000;
    $display("FAIL timeout");
    errors = errors + 1;
    finish_test;
end
endmodule
