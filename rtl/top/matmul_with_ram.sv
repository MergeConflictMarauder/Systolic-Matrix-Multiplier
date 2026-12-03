`timescale 1ns/1ns

//////////////////////////////////////////////////////////////////////////
// Start/done top levels for the RAM-backed matrix multiplier.
// By default, matrix_multiplication uses a 4x4 array and one RAM per matrix.
// Compile with +define+MATMUL_8X8 and rtl/array/matmul_8x8.sv for
// matrix_multiplication_8x8, which uses two RAMs per matrix.
// The dual-port ram module is compiled in both cases.
// Compile matmul_pkg.sv first.
//////////////////////////////////////////////////////////////////////////

`ifndef MATMUL_8X8
//////////////////////////////////////////////////////////////////////////
// 4x4 matrix multiplication with RAMs
//////////////////////////////////////////////////////////////////////////
module matrix_multiplication
    import matmul_pkg::*;
(
    input  logic                         clk,
    input  logic                         resetn,
    input  logic                         pe_resetn,
    input  logic [AWIDTH-1:0]            address_mat_a, address_mat_b, address_mat_c,
    input  logic [ADDR_STRIDE_WIDTH-1:0] address_stride_a, address_stride_b, address_stride_c,
    input  logic [AWIDTH-1:0]            addr_a,
    output vec_t                         rdata_a,
    input  vec_t                         wdata_a,
    input  logic [MASK_WIDTH-1:0]        we_a,
    input  logic [AWIDTH-1:0]            addr_b,
    output vec_t                         rdata_b,
    input  vec_t                         wdata_b,
    input  logic [MASK_WIDTH-1:0]        we_b,
    input  logic [AWIDTH-1:0]            addr_c,
    output vec_t                         rdata_c,
    input  vec_t                         wdata_c,
    input  logic [MASK_WIDTH-1:0]        we_c,
    input  logic                         start, //starts the matmul operation
    output logic                         done,   //asserts when matmul operation is complete
    output logic [4:0]                   exception_flags
);

    logic [AWIDTH-1:0]     a_addr, b_addr, c_addr;
    vec_t                  a_data, b_data, c_data_out;
    logic [MASK_WIDTH-1:0] result_we;

    // Port 0 serves the matmul; port 1 serves the external interface.
    // addr, d, we, and q denote address, write data, write enable, and read data.
    // The matmul reads A and B and writes C when c_data_available is asserted.
    ////////////////////////////////////////////////////////////////
    // RAM matrix A
    ////////////////////////////////////////////////////////////////
    ram matrix_A (.clk, .addr0(a_addr), .d0('0), .we0('0), .q0(a_data),
                  .addr1(addr_a), .d1(wdata_a), .we1(we_a), .q1(rdata_a));

    ////////////////////////////////////////////////////////////////
    // RAM matrix B
    ////////////////////////////////////////////////////////////////
    ram matrix_B (.clk, .addr0(b_addr), .d0('0), .we0('0), .q0(b_data),
                  .addr1(addr_b), .d1(wdata_b), .we1(we_b), .q1(rdata_b));

    ////////////////////////////////////////////////////////////////
    // RAM matrix C
    ////////////////////////////////////////////////////////////////
    ram matrix_C (.clk, .addr0(c_addr), .d0(c_data_out), .we0(result_we), .q0(),
                  .addr1(addr_c), .d1(wdata_c), .we1(we_c), .q1(rdata_c));

    //fsm to start matmul
    typedef enum logic [3:0] {
        IDLE      = 4'b0000,
        START     = 4'b0001,
        WAIT_DONE = 4'b1010
    } state_t;

    state_t state;
    logic   start_mat_mul, done_mat_mul;

    always_ff @(posedge clk) begin
        if (!resetn) begin
            state         <= IDLE;
            start_mat_mul <= 1'b0;
        end else begin
            case (state)
                IDLE: begin
                    start_mat_mul <= 1'b0;
                    if (start) state <= START;
                end
                START: begin
                    start_mat_mul <= 1'b1;
                    state         <= WAIT_DONE;
                end
                WAIT_DONE: begin
                    if (done_mat_mul) begin
                        start_mat_mul <= 1'b0;
                        state         <= IDLE;
                    end
                end
                default: state <= IDLE;
            endcase
        end
    end

    assign done = done_mat_mul;

    logic c_data_available;
    assign result_we = {MASK_WIDTH{c_data_available}};

    logic reset, pe_reset;
    assign reset    = ~resetn;
    assign pe_reset = ~pe_resetn;

//matmul instance
    matmul_4x4_systolic u_matmul_4x4 (
        .*,  // clk, reset, pe_reset, start_mat_mul, done_mat_mul, address_mat_*, address_stride_*,
             // a_data, b_data, c_data_out, a_addr, b_addr, c_addr, c_data_available
        .a_mem_access(), .b_mem_access(),
        .a_data_in('0),  // not used: this matmul is the only block (a_loc = b_loc = 0)
        .b_data_in('0),
        .c_data_in('0),
        .a_data_out(),
        .b_data_out(),
        .validity_mask_a_rows('1),
        .validity_mask_a_cols_b_rows('1),
        .validity_mask_b_cols('1),
        .final_mat_mul_size(8'd4),
        .a_loc(8'd0),
        .b_loc(8'd0)
    );

endmodule

`else
//////////////////////////////////////////////////////////////////////////
// 8x8 matrix multiplication with RAMs
//////////////////////////////////////////////////////////////////////////
// Start/done control and six dual-port RAM banks.
// Each 32-bit bank holds four FP8 lanes; port 0 serves the accelerator, port 1 the host.
module matrix_multiplication_8x8
    import matmul_pkg::*;
(
    input  logic                         clk,
    input  logic                         resetn, pe_resetn,
    input  logic [AWIDTH-1:0]            address_mat_a, address_mat_b, address_mat_c,
    input  logic [ADDR_STRIDE_WIDTH-1:0] address_stride_a, address_stride_b, address_stride_c,
    input  logic                         start,
    output logic                         done,
    output logic [4:0]                   exception_flags,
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
    logic reset, pe_reset;
    assign reset    = ~resetn;
    assign pe_reset = ~pe_resetn;

    logic [AWIDTH-1:0] a_addr_0, a_addr_1, b_addr_0, b_addr_1, c_addr_0, c_addr_1;
    vec_t a_data_0, a_data_1, b_data_0, b_data_1;
    vec_t c_data_0, c_data_1;
    logic c_data_available;
    logic [MASK_WIDTH-1:0] we_c;
    assign we_c = {MASK_WIDTH{c_data_available}};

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

    typedef enum logic [1:0] {IDLE, START, WAIT_DONE} state_t;
    state_t state;
    logic start_mat_mul, done_mat_mul;

    always_ff @(posedge clk) begin
        if (reset) begin
            state         <= IDLE;
            start_mat_mul <= 1'b0;
        end else begin
            case (state)
                IDLE: begin
                    start_mat_mul <= 1'b0;
                    if (start) state <= START;
                end
                START: begin
                    start_mat_mul <= 1'b1;
                    state         <= WAIT_DONE;
                end
                WAIT_DONE: if (done_mat_mul) begin
                    start_mat_mul <= 1'b0;
                    state         <= IDLE;
                end
                default: state <= IDLE;
            endcase
        end
    end
    assign done = done_mat_mul;

    // The internal RAM read ports sample an address on every clock.
    matmul_8x8_systolic u_matmul_8x8 (.a_mem_access(), .b_mem_access(), .*);
endmodule
`endif

//////////////////////////////////////////////////////////////////////////
// Dual-port RAM (shared by both top levels)
//////////////////////////////////////////////////////////////////////////
module ram
    import matmul_pkg::*;
(
    input  logic                  clk,
    input  logic [AWIDTH-1:0]     addr0, addr1,
    input  vec_t                  d0, d1,
    input  logic [MASK_WIDTH-1:0] we0, we1,
    output vec_t                  q0, q1
);

    // Testbenches preload this array through hierarchical references
    // (e.g. u_matmul.matrix_A.ram[i] for 4x4 or u_matmul.matrix_A0.ram[k] for 8x8).
    // Both ports can write it, so it has multiple writers. Using plain always
    // blocks avoids the always_ff restriction.
    vec_t ram [2**AWIDTH-1:0];

    always @(posedge clk) begin
        if (|we0) ram[addr0] <= d0;
        q0 <= ram[addr0];
    end

    always @(posedge clk) begin
        if (|we1) ram[addr1] <= d1;
        q1 <= ram[addr1];
    end

endmodule
