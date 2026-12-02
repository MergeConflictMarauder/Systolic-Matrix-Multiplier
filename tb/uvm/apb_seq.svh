class apb_seq extends uvm_sequence #(apb_master_seq_item);
    `uvm_object_utils(apb_seq)

    bit [matmul_pkg::AWIDTH-1:0] addr_a = 16, addr_b = 32, addr_c = 64;
    bit [matmul_pkg::ADDR_STRIDE_WIDTH-1:0] stride_a = 1, stride_b = 2, stride_c = 3;
    int unsigned max_polls = 100;
    typedef enum {START_AND_POLL, START_ONLY, POLL_ONLY} operation_e;
    operation_e operation = START_AND_POLL;

    function new(string name = "apb_seq");
        super.new(name);
    endfunction

    virtual function void do_print(uvm_printer printer);
        super.do_print(printer);
        printer.print_field_int("addr_a", addr_a, $bits(addr_a), UVM_HEX);
        printer.print_field_int("addr_b", addr_b, $bits(addr_b), UVM_HEX);
        printer.print_field_int("addr_c", addr_c, $bits(addr_c), UVM_HEX);
        printer.print_field_int("stride_a", stride_a, $bits(stride_a), UVM_DEC);
        printer.print_field_int("stride_b", stride_b, $bits(stride_b), UVM_DEC);
        printer.print_field_int("stride_c", stride_c, $bits(stride_c), UVM_DEC);
        printer.print_field_int("max_polls", max_polls, $bits(max_polls), UVM_UNSIGNED);
    endfunction

    local task transfer(string register_name, bit [`REG_ADDRWIDTH-1:0] index,
                        apb_master_seq_item::apb_transfer_direction_t direction,
                        bit [`REG_DATAWIDTH-1:0] write_data = '0);
        req = apb_master_seq_item::type_id::create(register_name);
        start_item(req);
        req.apb_tr = direction;
        req.addr = index;  // The DUT uses register indices, including odd addresses.
        req.data = write_data;
        req.delay = 0;
        finish_item(req);
        `uvm_info("MATMUL_APB", $sformatf("%s %s (index %0d) data=0x%04h",
                  direction.name(), register_name, index, req.data[`REG_DATAWIDTH-1:0]), UVM_LOW)
    endtask

    local task program_and_start();
        transfer("ADDR_A",   `REG_MATA_ADDR, apb_master_seq_item::WRITE, addr_a);
        transfer("ADDR_B",   `REG_MATB_ADDR, apb_master_seq_item::WRITE, addr_b);
        transfer("ADDR_C",   `REG_MATC_ADDR, apb_master_seq_item::WRITE, addr_c);
        transfer("STRIDE_A", `REG_STRA_ADDR, apb_master_seq_item::WRITE, stride_a);
        transfer("STRIDE_B", `REG_STRB_ADDR, apb_master_seq_item::WRITE, stride_b);
        transfer("STRIDE_C", `REG_STRC_ADDR, apb_master_seq_item::WRITE, stride_c);
        transfer("START",    `REG_STRT_ADDR, apb_master_seq_item::WRITE, 16'h0001);
    endtask

    local task poll_done();
        repeat (max_polls) begin
            transfer("DONE", `REG_DONE_ADDR, apb_master_seq_item::READ);
            if (req.data[15] === 1'b1)
                return;
        end
        `uvm_fatal("DONE_TIMEOUT", $sformatf("DONE[15] stayed unasserted for %0d APB reads", max_polls))
    endtask

    virtual task body();
        if (operation != POLL_ONLY)
            program_and_start();
        if (operation != START_ONLY)
            poll_done();
    endtask
endclass
