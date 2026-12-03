`timescale 1ns/1ps

module mem_uvm_tb;
    import uvm_pkg::*;
    import matmul_pkg::*;
    import mem_test_pkg::*;

    bit pclk;
    bit preset_n;

    wire clk;
    wire reset;
    wire [AWIDTH-1:0] c_addr;
    wire c_data_available;
    wire [`REG_DATAWIDTH-1:0] prdata;

    apb_if apb(pclk, preset_n);
    mem_if a_mem_bus(clk, reset);
    mem_if b_mem_bus(clk, reset);
    mem_if c_mem_bus(clk, reset);

    always #10 pclk = ~pclk;

    initial begin
        repeat (3) @(negedge pclk);
        preset_n = 1;
    end

    assign apb.PRDATA = $unsigned(prdata);

    // C is an output from the DUT, so its write agent receives both banks together.
    assign c_mem_bus.enable = {NUM_MEM_BANKS{c_data_available}};
    assign c_mem_bus.addr = {NUM_MEM_BANKS{c_addr}};

    matmul_ext_mem dut (
        .PCLK(pclk), .PRESETn(preset_n), .PADDR(apb.PADDR[`REG_ADDRWIDTH-1:0]),
        .PSEL(apb.PSEL), .PENABLE(apb.PENABLE), .PWRITE(apb.PWRITE),
        .PWDATA(apb.PWDATA[`REG_DATAWIDTH-1:0]), .PRDATA(prdata), .PREADY(apb.PREADY),
        .clk(clk), .reset(reset),
        .a_data(a_mem_bus.read_data), .a_addr(a_mem_bus.addr), .a_mem_access(a_mem_bus.enable),
        .b_data(b_mem_bus.read_data), .b_addr(b_mem_bus.addr), .b_mem_access(b_mem_bus.enable),
        .c_data_out(c_mem_bus.write_data), .c_addr(c_addr), .c_data_available(c_data_available)
    );

`ifdef LAB6_PART3
    // Keep the ordinary Part 2 testbench behavior unchanged unless the
    // dedicated Part 3 targets are selected.
    initial begin
        if ($test$plusargs("INJECT_ERROR"))
            $dumpfile("part3_inject.vcd");
        else
            $dumpfile("part3.vcd");
        $dumpvars(0, mem_uvm_tb);
    end

    // Inject one illegal C write in idle, before APB finishes programming
    // the registers. A falling-edge force is stable for one sampled posedge.
    initial begin
        if ($test$plusargs("INJECT_ERROR")) begin
            wait (preset_n == 1'b1);
            @(negedge pclk);
            if (dut.start_mat_mul !== 1'b0)
                $fatal(1, "Fault injection requires idle DUT");
            $display("[INJECT_BEGIN] Forcing C write enable while idle at %0t", $time);
            force dut.c_data_available = 1'b1;
            @(negedge pclk);
            release dut.c_data_available;
            $display("[INJECT_RELEASE] Released C write enable at %0t", $time);
        end
    end
`endif

    initial begin
        uvm_config_db#(virtual apb_if)::set(null, "uvm_test_top.env", "apb_vif", apb);
        uvm_config_db#(virtual mem_if)::set(null, "uvm_test_top.env.a_agent", "vif", a_mem_bus);
        uvm_config_db#(virtual mem_if)::set(null, "uvm_test_top.env.b_agent", "vif", b_mem_bus);
        uvm_config_db#(virtual mem_if)::set(null, "uvm_test_top.env.c_agent", "vif", c_mem_bus);
        run_test("matmul_mem_test");
    end
endmodule

