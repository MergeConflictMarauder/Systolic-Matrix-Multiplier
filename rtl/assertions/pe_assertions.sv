`timescale 1ns/1ps

// Unit-level checker reused by every processing_element instance.
module pe_assertions
    import matmul_pkg::*;
(
    input logic clk, reset,
    input data_t in_a, in_b, out_a, out_b, out_c
);
    // The PE's reset is synchronous. Check the result of the previous
    // sampled edge, even if reset changes at the next edge.
    PE_A_FORWARD: assert property (@(posedge clk)
        !reset |=> out_a == $past(in_a))
    else $error("[ASSERT_FAIL] PE_A_FORWARD: incorrect A propagation (%m)");

    PE_B_FORWARD: assert property (@(posedge clk)
        !reset |=> out_b == $past(in_b))
    else $error("[ASSERT_FAIL] PE_B_FORWARD: incorrect B propagation (%m)");

    PE_FORWARD_RESET: assert property (@(posedge clk)
        reset |=> (out_a == '0 && out_b == '0))
    else $error("[ASSERT_FAIL] PE_FORWARD_RESET: forwarding registers not cleared (%m)");

    PE_ACC_RESET: assert property (@(posedge clk)
        reset |=> out_c == '0)
    else $error("[ASSERT_FAIL] PE_ACC_RESET: accumulator not cleared (%m)");

    // Optional hierarchy evidence for the lab report.
    initial if ($test$plusargs("PRINT_PE_BINDS"))
        $display("[PE_BIND] %m");
endmodule

// Module-type bind applies to all 16 PEs of each of the four 4x4 tiles.
bind processing_element pe_assertions u_pe_assertions (
    .clk(clk), .reset(reset), .in_a(in_a), .in_b(in_b),
    .out_a(out_a), .out_b(out_b), .out_c(out_c)
);
