`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company:
// Engineer: Bhuvika
// Module Name: UART_Core_tb
// Description:
// Self-checking testbench for UART Core
// Loopback Test:
// TX -----> RX
//////////////////////////////////////////////////////////////////////////////////

module UART_Core_tb;
// PARAMETERS
parameter DATA_WIDTH = 8;
parameter CLK_FREQ   = 100_000_000;
localparam [2:0] BITS_8 = 3'd0;   // data_bits is 3 bits wide: 0 selects 8 bits
// TESTBENCH SIGNALS
reg clk;
reg reset;
reg [2:0] baud_sel;
reg [2:0] data_bits;
reg [1:0] parity_type;
reg stop_bits;
reg tx_start;
reg [DATA_WIDTH-1:0] tx_data;
wire tx_busy;
wire rx_busy;
wire tx;
wire rx;
wire [DATA_WIDTH-1:0] rx_data;
wire rx_done;
wire parity_error;
wire framing_error;

integer errors;
integer checks;
integer waited;
integer limit;
reg ok;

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

// LOOPBACK CONNECTION
assign rx = tx;
// CLOCK GENERATION (100 MHz)
initial clk = 1'b0;
always #5 clk = ~clk;
// UART CORE
UART_Core
#(
    .DATA_WIDTH(DATA_WIDTH),
    .CLK_FREQ(CLK_FREQ)
)
DUT
(
    .clk(clk),
    .reset(reset),
    .baud_sel(baud_sel),
    .data_bits(data_bits),
    .parity_type(parity_type),
    .stop_bits(stop_bits),
    .tx_start(tx_start),
    .tx_data(tx_data),
    .tx(tx),
    .tx_busy(tx_busy),
    .rx(rx),
    .rx_data(rx_data),
    .rx_done(rx_done),
    .rx_busy(rx_busy),
    .parity_error(parity_error),
    .framing_error(framing_error)
);

// Send one byte and wait for it, giving up after 15 bit periods
task loopback;
    input [7:0] payload;
    input [2:0] cfg_data_bits;
    input [1:0] cfg_parity_type;
    input cfg_stop_bits;
    reg [7:0] expected;
begin
    expected = (cfg_data_bits == BITS_8) ? payload
                                         : payload & (8'hFF >> (8 - cfg_data_bits));
    limit    = (CLK_FREQ / baud_of(baud_sel)) * 15;
    waited   = 0;
    @(negedge clk);
    data_bits   = cfg_data_bits;
    parity_type = cfg_parity_type;
    stop_bits   = cfg_stop_bits;
    tx_data     = payload;
    tx_start    = 1'b1;
    @(negedge clk);
    tx_start = 1'b0;
    tx_data  = ~payload;       // Must not affect the frame in progress
    while(!rx_done && waited < limit)
    begin
        @(negedge clk);
        waited = waited + 1;
    end
    ok = (rx_done === 1'b1 && rx_data === expected &&
          parity_error === 1'b0 && framing_error === 1'b0);
    checks = checks + 1;
    if(!ok) errors = errors + 1;
    $display("%0s baud=%0d data_bits=%0d parity=%b two_stop=%b sent=%h got=%h done=%b pe=%b fe=%b",
             ok ? "PASS" : "FAIL", baud_of(baud_sel), cfg_data_bits, cfg_parity_type,
             cfg_stop_bits, expected, rx_data, rx_done, parity_error, framing_error);
end
endtask

integer b;

// TEST SEQUENCE
initial
begin
    errors      = 0;
    checks      = 0;
    reset       = 1'b1;
    baud_sel    = 3'd4;          // 115200 Baud
    data_bits   = BITS_8;
    parity_type = 2'b00;
    stop_bits   = 1'b0;
    tx_start    = 1'b0;
    tx_data     = 8'h00;
    repeat(10) @(negedge clk);
    reset = 1'b0;

    // 8N1, 8E1, 8O2, then shorter frames
    loopback(8'h55, BITS_8, 2'b00, 1'b0);
    loopback(8'hA5, BITS_8, 2'b01, 1'b0);
    loopback(8'h3C, BITS_8, 2'b10, 1'b1);
    loopback(8'hFF, BITS_8, 2'b00, 1'b0);
    loopback(8'h01, 3'd5,   2'b00, 1'b0);
    loopback(8'h2A, 3'd6,   2'b01, 1'b0);
    loopback(8'h55, 3'd7,   2'b10, 1'b1);

    // Every baud rate, changed without a reset
    for(b = 0; b < 8; b = b + 1)
    begin
        baud_sel = b[2:0];
        loopback(8'h96, BITS_8, 2'b00, 1'b0);
        loopback(8'h5B, BITS_8, 2'b10, 1'b1);
    end
    finish_test;
end
endmodule
