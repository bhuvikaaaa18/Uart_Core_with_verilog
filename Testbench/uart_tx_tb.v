`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company:
// Engineer: Bhuvika
// Module Name: UART_TX_tb
// Description:
// Self-checking testbench for Configurable UART Transmitter.
// Decodes the tx line using ideal bit times and checks every bit.
//////////////////////////////////////////////////////////////////////////////////

module UART_TX_tb;
parameter DATA_WIDTH = 8;
parameter CLK_FREQ   = 100_000_000;
localparam [2:0] BITS_8 = 3'd0;   // data_bits is 3 bits wide: 0 selects 8 bits

reg clk;
reg reset;
reg tx_start;
reg [DATA_WIDTH-1:0] tx_data;
reg [2:0] baud_sel;
reg [2:0] data_bits;
reg [1:0] parity_type;
reg stop_bits;
wire baud_tick;
wire sample_tick;
wire tx;
wire busy;

integer errors;
integer checks;
integer i;
integer n;
integer bad;
real bit_time;
reg parity;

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

UART_TX #(.DATA_WIDTH(DATA_WIDTH)) DUT
(
    .clk(clk),
    .reset(reset),
    .baud_tick(baud_tick),
    .tx_start(tx_start),
    .tx_data(tx_data),
    .data_bits(data_bits),
    .parity_type(parity_type),
    .stop_bits(stop_bits),
    .tx(tx),
    .busy(busy)
);

task expect_bit;
    input value;
begin
    if(tx !== value) bad = bad + 1;
    #(bit_time);
end
endtask

// disturb = 1 changes tx_data and the configuration right after the start pulse
task send_and_check;
    input [7:0] payload;
    input [2:0] cfg_data_bits;
    input [1:0] cfg_parity_type;
    input cfg_stop_bits;
    input disturb;
begin
    bad      = 0;
    bit_time = 1.0e9 / baud_of(baud_sel);
    n        = (cfg_data_bits == BITS_8) ? 8 : cfg_data_bits;
    @(negedge clk);
    tx_data     = payload;
    data_bits   = cfg_data_bits;
    parity_type = cfg_parity_type;
    stop_bits   = cfg_stop_bits;
    tx_start    = 1'b1;
    @(negedge clk);
    tx_start = 1'b0;
    if(busy !== 1'b1) bad = bad + 1;
    if(disturb)
    begin
        tx_data     = payload ^ 8'h01;
        data_bits   = (cfg_data_bits == 3'd5) ? BITS_8 : 3'd5;
        parity_type = ~cfg_parity_type;
        stop_bits   = ~cfg_stop_bits;
    end

    wait(tx == 1'b0);
    #(bit_time / 2);                       // Middle of the start bit
    expect_bit(1'b0);
    parity = (cfg_parity_type == 2'b10);   // Odd parity starts at 1
    for(i = 0; i < n; i = i + 1)
    begin
        parity = parity ^ payload[i];
        expect_bit(payload[i]);
    end
    if(cfg_parity_type != 2'b00)
        expect_bit(parity);
    if(cfg_stop_bits)
    begin
        if(busy !== 1'b1) bad = bad + 1;   // Still busy in the first of 2 stop bits
        expect_bit(1'b1);
    end
    expect_bit(1'b1);
    if(busy !== 1'b0 || tx !== 1'b1) bad = bad + 1;

    checks = checks + 1;
    if(bad != 0) errors = errors + 1;
    $display("%0s data=%h bits=%0d parity=%b two_stop=%b baud=%0d disturb=%b",
             (bad == 0) ? "PASS" : "FAIL", payload, n, cfg_parity_type,
             cfg_stop_bits, baud_of(baud_sel), disturb);
end
endtask

integer d;
integer p;
integer s;

initial
begin
    errors      = 0;
    checks      = 0;
    reset       = 1'b1;
    tx_start    = 1'b0;
    tx_data     = 8'h00;
    baud_sel    = 3'd4;      // 115200 baud
    data_bits   = BITS_8;
    parity_type = 2'b00;
    stop_bits   = 1'b0;
    repeat(10) @(negedge clk);
    reset = 1'b0;

    // Every data length, parity and stop bit setting, steady then disturbed
    for(d = 5; d <= 8; d = d + 1)
        for(p = 0; p < 3; p = p + 1)
            for(s = 0; s < 2; s = s + 1)
            begin
                send_and_check(8'h55, d[2:0], p[1:0], s[0], 1'b0);
                send_and_check(8'hA7, d[2:0], p[1:0], s[0], 1'b1);
            end

    // Fastest baud rate
    baud_sel = 3'd7;
    send_and_check(8'hA5, BITS_8, 2'b01, 1'b0, 1'b0);
    finish_test;
end

// Timeout
initial
begin
    #20_000_000;
    $display("FAIL timeout");
    errors = errors + 1;
    finish_test;
end
endmodule
