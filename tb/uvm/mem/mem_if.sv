`timescale 1ns/1ps

// Two-bank memory bus used by the DUT and its reactive UVM memory agents.
interface mem_if(
    input logic clk,
    input logic reset
);
    import matmul_pkg::*;

    logic [NUM_MEM_BANKS-1:0]             enable;
    logic [NUM_MEM_BANKS-1:0][AWIDTH-1:0] addr;
    vec_t [NUM_MEM_BANKS-1:0]             write_data;
    vec_t [NUM_MEM_BANKS-1:0]             read_data;

    // Sample requests immediately before each rising edge, before DUT state advances.
    clocking slave_cb @(posedge clk);
        default input #1step;
        input reset, enable, addr, write_data;
    endclocking
endinterface
