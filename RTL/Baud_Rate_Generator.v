`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company:
// Engineer: Bhuvika
// Module Name: Baud_Rate_Generator
// Description:
// Generates:
// 1. baud_tick   : 1x baud rate tick (UART TX)
// 2. sample_tick : 16x oversampling tick (UART RX)
//////////////////////////////////////////////////////////////////////////////////

module Baud_Rate_Generator #(
    parameter integer CLK_FREQ    = 100_000_000,
    parameter integer OVERSAMPLE  = 16
)(
    input  wire       clk,
    input  wire       reset,
    input  wire [2:0] baud_sel,

    output reg        baud_tick,
    output reg        sample_tick
);
    //----------------------------------------------------------
    // Registers
    //----------------------------------------------------------
    reg [2:0]  baud_sel_prev;
    reg [31:0] baud_rate;
    reg [31:0] sample_rate;
    reg [31:0] baud_acc;
    reg [31:0] sample_acc;
    wire [31:0] baud_next   = baud_acc   + baud_rate;
    wire [31:0] sample_next = sample_acc + sample_rate;
    //----------------------------------------------------------
    // Baud Rate Selection
    //----------------------------------------------------------
    always @(*) begin
        case (baud_sel)
            3'd0: baud_rate = 32'd9600;
            3'd1: baud_rate = 32'd19200;
            3'd2: baud_rate = 32'd38400;
            3'd3: baud_rate = 32'd57600;
            3'd4: baud_rate = 32'd115200;
            3'd5: baud_rate = 32'd230400;
            3'd6: baud_rate = 32'd460800;
            3'd7: baud_rate = 32'd921600;
            default: baud_rate = 32'd9600;
        endcase
    end
    //----------------------------------------------------------
    // Tick Generation (fractional accumulator)
    // Each clock adds the wanted tick rate. When the sum reaches
    // CLK_FREQ a tick is issued and the remainder is kept, so the
    // average rate is exact and each tick is at most 1 clock off.
    // Requires CLK_FREQ >= highest baud rate * OVERSAMPLE.
    //----------------------------------------------------------
    always @(*) begin
        sample_rate = baud_rate * OVERSAMPLE;
    end
    //----------------------------------------------------------
    // Accumulators & Tick Outputs
    //----------------------------------------------------------
    always @(posedge clk) begin
        if (reset) begin
            baud_sel_prev <= baud_sel;
            baud_acc          <= 32'd0;
            sample_acc        <= 32'd0;
            baud_tick         <= 1'b0;
            sample_tick       <= 1'b0;
        end
        // Restart accumulators if baud rate changes
        else if (baud_sel != baud_sel_prev) begin
            baud_sel_prev     <= baud_sel;
            baud_acc          <= 32'd0;
            sample_acc        <= 32'd0;
            baud_tick         <= 1'b0;
            sample_tick       <= 1'b0;
        end
        else begin
            //----------------------------
            // Baud Tick Generator (1x)
            //----------------------------
            if (baud_next >= CLK_FREQ) begin
                baud_acc  <= baud_next - CLK_FREQ;
                baud_tick <= 1'b1;
            end
            else begin
                baud_acc  <= baud_next;
                baud_tick <= 1'b0;
            end
            //----------------------------
            // Sample Tick Generator (16x)
            //----------------------------
            if (sample_next >= CLK_FREQ) begin
                sample_acc  <= sample_next - CLK_FREQ;
                sample_tick <= 1'b1;
            end
            else begin
                sample_acc  <= sample_next;
                sample_tick <= 1'b0;
            end
        end
    end
endmodule
