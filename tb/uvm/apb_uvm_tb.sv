`timescale 1ns/1ps

module apb_uvm_tb;
    import uvm_pkg::*;
    import apb_env_pkg::*;

    bit clk;
    bit preset_n;
    logic [`REG_DATAWIDTH-1:0] rd_data;

    apb_if apb_bus(clk, preset_n);

    always #10 clk = ~clk;

    // PRESETn is active low; release it after three falling edges.
    initial begin
        repeat (3) @(negedge clk);
        preset_n = 1'b1;
    end

    // Widen the DUT's 16-bit read response to the 32-bit APB data bus.
    assign apb_bus.PRDATA = $unsigned(rd_data);

    matrix_multiplication_8x8_apb u_matmul (
        .PCLK(clk),
        .PRESETn(preset_n),
        .PADDR(apb_bus.PADDR[`REG_ADDRWIDTH-1:0]),
        .PWRITE(apb_bus.PWRITE),
        .PSEL(apb_bus.PSEL),
        .PENABLE(apb_bus.PENABLE),
        .PWDATA(apb_bus.PWDATA[`REG_DATAWIDTH-1:0]),
        .PRDATA(rd_data),
        .PREADY(apb_bus.PREADY),

        // This top level uses internal RAMs, so its external RAM ports are unused.
        .addr_a0(10'b0), .wdata_a0(32'b0), .we_a0(4'b0), .rdata_a0(),
        .addr_a1(10'b0), .wdata_a1(32'b0), .we_a1(4'b0), .rdata_a1(),
        .addr_b0(10'b0), .wdata_b0(32'b0), .we_b0(4'b0), .rdata_b0(),
        .addr_b1(10'b0), .wdata_b1(32'b0), .we_b1(4'b0), .rdata_b1(),
        .addr_c0(10'b0), .wdata_c0(32'b0), .we_c0(4'b0), .rdata_c0(),
        .addr_c1(10'b0), .wdata_c1(32'b0), .we_c1(4'b0), .rdata_c1()
    );

    initial begin
        uvm_config_db#(virtual apb_if)::set(null, "uvm_test_top.env", "apb_vif", apb_bus);
        run_test("apb_test");
    end
endmodule
