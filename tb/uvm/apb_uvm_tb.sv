`timescale 1ns/1ps

module apb_uvm_tb;
    import uvm_pkg::*;
    import apb_env_pkg::*;

    bit clk;
    bit preset_n;
    logic [`REG_DATAWIDTH-1:0] read_data;
    apb_if bus(clk, preset_n);

    always #10 clk = ~clk;
    initial begin
        repeat (3) @(negedge clk);
        preset_n = 1'b1;
    end

    // The VIP uses a 32-bit bus. The DUT takes register indices directly.
    assign bus.PRDATA = $unsigned(read_data);
    matrix_multiplication_8x8_apb u_matmul (
        .PCLK(clk), .PRESETn(preset_n),
        .PADDR(bus.PADDR[`REG_ADDRWIDTH-1:0]), .PWRITE(bus.PWRITE),
        .PSEL(bus.PSEL), .PENABLE(bus.PENABLE),
        .PWDATA(bus.PWDATA[`REG_DATAWIDTH-1:0]), .PRDATA(read_data), .PREADY(bus.PREADY),
        .bram_addr_a0_ext (10'b0), .bram_wdata_a0_ext(32'b0), .bram_we_a0_ext(4'b0), .bram_rdata_a0_ext(),
        .bram_addr_a1_ext (10'b0), .bram_wdata_a1_ext(32'b0), .bram_we_a1_ext(4'b0), .bram_rdata_a1_ext(),
        .bram_addr_b0_ext (10'b0), .bram_wdata_b0_ext(32'b0), .bram_we_b0_ext(4'b0), .bram_rdata_b0_ext(),
        .bram_addr_b1_ext (10'b0), .bram_wdata_b1_ext(32'b0), .bram_we_b1_ext(4'b0), .bram_rdata_b1_ext(),
        .bram_addr_c0_ext (10'b0), .bram_wdata_c0_ext(32'b0), .bram_we_c0_ext(4'b0), .bram_rdata_c0_ext(),
        .bram_addr_c1_ext (10'b0), .bram_wdata_c1_ext(32'b0), .bram_we_c1_ext(4'b0), .bram_rdata_c1_ext()
    );

    `include "matmul_test_utils.vh"

    initial begin
        uvm_config_db#(virtual apb_if)::set(null, "uvm_test_top*", "apb_vif", bus);
        run_test("apb_test");
    end
endmodule
