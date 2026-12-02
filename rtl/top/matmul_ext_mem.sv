`timescale 1ns/1ps

// APB-controlled 8x8 array with external synchronous matrix memories.
// Bank 0 carries lanes 0..3 and bank 1 carries lanes 4..7.
module matmul_ext_mem
    import matmul_pkg::*;
(
    input  logic                       PCLK, PRESETn,
    input  logic [`REG_ADDRWIDTH-1:0]  PADDR,
    input  logic                       PWRITE, PSEL, PENABLE,
    input  logic [`REG_DATAWIDTH-1:0]  PWDATA,
    output logic [`REG_DATAWIDTH-1:0]  PRDATA,
    output logic                       PREADY,

    output logic                       clk, reset,
    input  vec_t [1:0]                 a_data, b_data,
    output logic [1:0][AWIDTH-1:0]     a_addr, b_addr,
    output logic [1:0]                 a_mem_access, b_mem_access,
    output vec_t [1:0]                 c_data_out,
    output logic [AWIDTH-1:0]          c_addr,
    output logic                       c_data_available
);
    assign clk = PCLK;
    assign reset = ~PRESETn;

    logic start_mat_mul, done_mat_mul;
    logic [4:0] exception_flags;
    logic [AWIDTH-1:0] address_mat_a, address_mat_b, address_mat_c;
    logic [ADDR_STRIDE_WIDTH-1:0] address_stride_a, address_stride_b, address_stride_c;

    apb_slave u_apb (
        .start(start_mat_mul), .done(done_mat_mul), .flags(exception_flags), .*
    );

    matmul_8x8_systolic u_matmul_8x8 (
        .pe_reset(reset),
        .a_data_0(a_data[0]), .a_data_1(a_data[1]),
        .b_data_0(b_data[0]), .b_data_1(b_data[1]),
        .a_addr_0(a_addr[0]), .a_addr_1(a_addr[1]),
        .b_addr_0(b_addr[0]), .b_addr_1(b_addr[1]),
        .c_data_0(c_data_out[0]), .c_data_1(c_data_out[1]),
        .c_addr_0(c_addr), .c_addr_1(), // Both banks write the same column address.
        .*
    );
endmodule
