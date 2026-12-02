`timescale 1ns/1ps

interface mem_if(input logic clk, reset);
    import matmul_pkg::*;

    logic [1:0]             enable;
    logic [1:0][AWIDTH-1:0] addr;
    vec_t [1:0]             write_data, read_data;

    // Sample the DUT request before its rising-edge registers advance.
    clocking slave_cb @(posedge clk);
        default input #1step;
        input reset, enable, addr, write_data;
    endclocking
endinterface
