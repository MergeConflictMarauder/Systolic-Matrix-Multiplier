`timescale 1ns/1ps

module mem_uvm_tb;
    import uvm_pkg::*;
    import matmul_pkg::*;
    import mem_test_pkg::*;

    bit pclk, preset_n;
    wire clk, reset;
    wire [AWIDTH-1:0] c_addr;
    wire c_data_available;
    wire [`REG_DATAWIDTH-1:0] prdata;
    apb_if apb(pclk, preset_n);
    mem_if a_bus(clk, reset), b_bus(clk, reset), c_bus(clk, reset);

    always #10 pclk = ~pclk;
    initial begin
        repeat (3) @(negedge pclk);
        preset_n = 1;
    end

    assign apb.PRDATA = $unsigned(prdata);
    assign c_bus.enable = {2{c_data_available}};
    assign c_bus.addr = {2{c_addr}};
    matmul_ext_mem dut (
        .PCLK(pclk), .PRESETn(preset_n), .PADDR(apb.PADDR[`REG_ADDRWIDTH-1:0]),
        .PSEL(apb.PSEL), .PENABLE(apb.PENABLE), .PWRITE(apb.PWRITE),
        .PWDATA(apb.PWDATA[`REG_DATAWIDTH-1:0]), .PRDATA(prdata), .PREADY(apb.PREADY),
        .clk(clk), .reset(reset),
        .a_data(a_bus.read_data), .a_addr(a_bus.addr), .a_mem_access(a_bus.enable),
        .b_data(b_bus.read_data), .b_addr(b_bus.addr), .b_mem_access(b_bus.enable),
        .c_data_out(c_bus.write_data), .c_addr(c_addr), .c_data_available(c_data_available)
    );

    initial begin
        uvm_config_db#(virtual apb_if)::set(null, "uvm_test_top.env", "apb_vif", apb);
        uvm_config_db#(virtual mem_if)::set(null, "uvm_test_top.env.a_agent", "vif", a_bus);
        uvm_config_db#(virtual mem_if)::set(null, "uvm_test_top.env.b_agent", "vif", b_bus);
        uvm_config_db#(virtual mem_if)::set(null, "uvm_test_top.env.c_agent", "vif", c_bus);
        run_test("matmul_mem_test");
    end
endmodule
