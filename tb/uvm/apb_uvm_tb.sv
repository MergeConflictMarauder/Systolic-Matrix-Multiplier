`timescale 1ns/1ps

module apb_uvm_tb;
    import uvm_pkg::*;
    import apb_env_pkg::*;

    bit clk;
    bit preset_n;
    logic [`REG_DATAWIDTH-1:0] dut_read_data;

    apb_if apb_bus(clk, preset_n);

    always #10 clk = ~clk;

    // PRESETn is active low; release it after three falling edges.
    initial begin
        repeat (3) @(negedge clk);
        preset_n = 1'b1;
    end

    // Widen the DUT's 16-bit read response to the VIP's 32-bit APB data bus.
    assign apb_bus.PRDATA = $unsigned(dut_read_data);

    matrix_multiplication_8x8_apb u_matmul (
        .PCLK(clk),
        .PRESETn(preset_n),
        .PADDR(apb_bus.PADDR[`REG_ADDRWIDTH-1:0]),
        .PWRITE(apb_bus.PWRITE),
        .PSEL(apb_bus.PSEL),
        .PENABLE(apb_bus.PENABLE),
        .PWDATA(apb_bus.PWDATA[`REG_DATAWIDTH-1:0]),
        .PRDATA(dut_read_data),
        .PREADY(apb_bus.PREADY),

        // This top level uses internal RAMs, so its external RAM ports are unused.
        .bram_addr_a0_ext(10'b0), .bram_wdata_a0_ext(32'b0), .bram_we_a0_ext(4'b0), .bram_rdata_a0_ext(),
        .bram_addr_a1_ext(10'b0), .bram_wdata_a1_ext(32'b0), .bram_we_a1_ext(4'b0), .bram_rdata_a1_ext(),
        .bram_addr_b0_ext(10'b0), .bram_wdata_b0_ext(32'b0), .bram_we_b0_ext(4'b0), .bram_rdata_b0_ext(),
        .bram_addr_b1_ext(10'b0), .bram_wdata_b1_ext(32'b0), .bram_we_b1_ext(4'b0), .bram_rdata_b1_ext(),
        .bram_addr_c0_ext(10'b0), .bram_wdata_c0_ext(32'b0), .bram_we_c0_ext(4'b0), .bram_rdata_c0_ext(),
        .bram_addr_c1_ext(10'b0), .bram_wdata_c1_ext(32'b0), .bram_we_c1_ext(4'b0), .bram_rdata_c1_ext()
    );

    initial begin
        uvm_config_db#(virtual apb_if)::set(null, "uvm_test_top.env", "apb_vif", apb_bus);
        run_test("matmul_apb_test");
    end
endmodule
