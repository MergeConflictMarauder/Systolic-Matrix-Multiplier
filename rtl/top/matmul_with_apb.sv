`timescale 1ns/1ps

//////////////////////////////////////////////////////////////////////////
// 8x8 FP8 matrix multiplier with an APB control interface.
//
// Uses the same datapath and RAM organization as matrix_multiplication_8x8
// in matmul_with_ram.sv. The CPU writes the addresses, strides, and START
// over APB, polls DONE, and reads FLAGS. See apb_slave.sv for the register map.
//
//   APB bus ---> apb_slave ---start_mat_mul, address_mat_*, address_stride_*---> matmul_8x8_systolic
//                    ^                                                                 |
//                    +-------------------done_mat_mul, exception_flags-----------------+
//
// The six RAMs keep their external port 1, so the host side can load A and B
// and read C. PCLK clocks the whole design and PRESETn resets it. The 8x8
// array clears its PE accumulators at every start, so no separate PE reset port is needed.
//
// Compile rtl/matmul_pkg.sv first and rtl/apb_slave.sv before this file for the
// register width macros. Link the arrays under rtl/array, the FP8 units, and
// matmul_with_ram.sv for the ram module.
//////////////////////////////////////////////////////////////////////////
module matrix_multiplication_8x8_apb
    import matmul_pkg::*;
(
    // APB interface (16-bit registers)
    input  logic                         PCLK,
    input  logic                         PRESETn,
    input  logic [`REG_ADDRWIDTH-1:0]    PADDR,
    input  logic                         PWRITE,
    input  logic                         PSEL,
    input  logic                         PENABLE,
    input  logic [`REG_DATAWIDTH-1:0]    PWDATA,
    output logic [`REG_DATAWIDTH-1:0]    PRDATA,
    output logic                         PREADY,
    // External port-1 interface for A0 and A1 (rows 0..3, rows 4..7)
    input  logic [AWIDTH-1:0]            addr_a0, addr_a1,
    input  vec_t                         wdata_a0, wdata_a1,
    input  logic [MASK_WIDTH-1:0]        we_a0, we_a1,
    output vec_t                         rdata_a0, rdata_a1,
    // External port-1 interface for B0 and B1 (cols 0..3, cols 4..7)
    input  logic [AWIDTH-1:0]            addr_b0, addr_b1,
    input  vec_t                         wdata_b0, wdata_b1,
    input  logic [MASK_WIDTH-1:0]        we_b0, we_b1,
    output vec_t                         rdata_b0, rdata_b1,
    // External port-1 interface for C0 and C1 (rows 0..3, rows 4..7)
    input  logic [AWIDTH-1:0]            addr_c0, addr_c1,
    input  vec_t                         wdata_c0, wdata_c1,
    input  logic [MASK_WIDTH-1:0]        we_c0, we_c1,
    output vec_t                         rdata_c0, rdata_c1
);
    logic clk, reset, pe_reset;
    assign clk      = PCLK;
    assign reset    = ~PRESETn;
    assign pe_reset = reset;

    logic [AWIDTH-1:0] a_addr_0, a_addr_1, b_addr_0, b_addr_1, c_addr_0, c_addr_1;
    vec_t a_data_0, a_data_1, b_data_0, b_data_1;
    vec_t c_data_0, c_data_1;
    logic c_data_available;
    logic [MASK_WIDTH-1:0] we_c;
    assign we_c = {MASK_WIDTH{c_data_available}};

    //////////////////////////////////////////////////////////////////////
    // Dual-port RAM banks for matrices A, B, and C
    //////////////////////////////////////////////////////////////////////
    ram matrix_A0 (
        .clk(clk), .addr0(a_addr_0), .d0('0), .we0('0), .q0(a_data_0),
        .addr1(addr_a0), .d1(wdata_a0),
        .we1(we_a0), .q1(rdata_a0)
    );
    ram matrix_A1 (
        .clk(clk), .addr0(a_addr_1), .d0('0), .we0('0), .q0(a_data_1),
        .addr1(addr_a1), .d1(wdata_a1),
        .we1(we_a1), .q1(rdata_a1)
    );
    ram matrix_B0 (
        .clk(clk), .addr0(b_addr_0), .d0('0), .we0('0), .q0(b_data_0),
        .addr1(addr_b0), .d1(wdata_b0),
        .we1(we_b0), .q1(rdata_b0)
    );
    ram matrix_B1 (
        .clk(clk), .addr0(b_addr_1), .d0('0), .we0('0), .q0(b_data_1),
        .addr1(addr_b1), .d1(wdata_b1),
        .we1(we_b1), .q1(rdata_b1)
    );
    ram matrix_C0 (
        .clk(clk), .addr0(c_addr_0), .d0(c_data_0), .we0(we_c), .q0(),
        .addr1(addr_c0), .d1(wdata_c0),
        .we1(we_c0), .q1(rdata_c0)
    );
    ram matrix_C1 (
        .clk(clk), .addr0(c_addr_1), .d0(c_data_1), .we0(we_c), .q0(),
        .addr1(addr_c1), .d1(wdata_c1),
        .we1(we_c1), .q1(rdata_c1)
    );

    //////////////////////////////////////////////////////////////////////
    // The APB slave's START register drives start_mat_mul and stays high
    // until done_mat_mul.
    //////////////////////////////////////////////////////////////////////
    logic                         start_mat_mul, done_mat_mul;
    logic [4:0]                   exception_flags;
    logic [AWIDTH-1:0]            address_mat_a, address_mat_b, address_mat_c;
    logic [ADDR_STRIDE_WIDTH-1:0] address_stride_a, address_stride_b, address_stride_c;

    apb_slave u_apb (
        .PCLK             (PCLK),
        .PRESETn          (PRESETn),
        .PADDR            (PADDR),
        .PWRITE           (PWRITE),
        .PSEL             (PSEL),
        .PENABLE          (PENABLE),
        .PWDATA           (PWDATA),
        .PRDATA           (PRDATA),
        .PREADY           (PREADY),
        .start            (start_mat_mul),
        .address_mat_a    (address_mat_a),
        .address_mat_b    (address_mat_b),
        .address_mat_c    (address_mat_c),
        .address_stride_a (address_stride_a),
        .address_stride_b (address_stride_b),
        .address_stride_c (address_stride_c),
        .done             (done_mat_mul),
        .flags            (exception_flags)
    );

    // The internal RAM read ports sample an address on every clock.
    matmul_8x8_systolic u_matmul_8x8 (.a_mem_access(), .b_mem_access(), .*);
endmodule
