`timescale 1ns/1ps

// Part 3: interface-level checks for the external-memory 8x8 DUT.
module matmul_assertions
    import matmul_pkg::*;
(
    input logic clk, reset,
    input logic start_mat_mul, done_mat_mul, c_data_available,
    input logic [AWIDTH-1:0] c_addr, address_mat_c,
    input logic [ADDR_STRIDE_WIDTH-1:0] address_stride_c
);
    localparam int MATRIX_SIZE = 2 * MAT_MUL_SIZE;
    // Independent observation of accepted C column writes, not the DUT counter.
    int unsigned observed_writes;
    bit expected_fault_seen;

    always @(posedge clk) begin
        if (reset || !start_mat_mul)
            observed_writes <= 0;
        else if (c_data_available)
            observed_writes <= observed_writes + 1;
    end

    // A write must belong to an active operation. Only the deliberately
    // injected violation is nonfatal, allowing the testbench to release it.
    C_WRITE_ACTIVE: assert property (@(posedge clk) disable iff (reset)
        c_data_available |-> start_mat_mul)
    else begin
        if ($test$plusargs("INJECT_ERROR") && !expected_fault_seen) begin
            expected_fault_seen = 1;
            $display("[ASSERT_FAIL_EXPECTED] C_WRITE_ACTIVE at %0t: C write while START is low (%m)", $time);
        end else begin
            $error("[ASSERT_FAIL] C_WRITE_ACTIVE: C write while START is low (%m)");
        end
    end

    // Each operation must write columns 0..7 in order, starting at the
    // programmed base address and advancing by the programmed word stride.
    C_ADDR_STRIDE: assert property (@(posedge clk) disable iff (reset)
        (start_mat_mul && c_data_available) |->
        ((observed_writes < MATRIX_SIZE) &&
         (c_addr == AWIDTH'(address_mat_c + observed_writes * address_stride_c))))
    else $error("[ASSERT_FAIL] C_ADDR_STRIDE: unexpected C address or extra column (%m)");

    // This is the internal DONE pulse, NOT the sticky APB DONE register.
    DONE_PULSE: assert property (@(posedge clk) disable iff (reset)
        done_mat_mul |=> !done_mat_mul)
    else $error("[ASSERT_FAIL] DONE_PULSE: DONE lasted more than one cycle (%m)");

    // DONE is sampled one clock after the eighth accepted C write.
    // Equality checks both directions: no early DONE and no missing DONE.
    DONE_WRITE_COUNT: assert property (@(posedge clk) disable iff (reset)
        done_mat_mul == ((observed_writes == MATRIX_SIZE) && $past(c_data_available)))
    else $error("[ASSERT_FAIL] DONE_WRITE_COUNT: DONE did not coincide with eighth completed C write (%m)");
endmodule

bind matmul_ext_mem matmul_assertions u_matmul_assertions (
    .clk(clk), .reset(reset),
    .start_mat_mul(start_mat_mul), .done_mat_mul(done_mat_mul),
    .c_data_available(c_data_available), .c_addr(c_addr),
    .address_mat_c(address_mat_c), .address_stride_c(address_stride_c)
);
