// Return read data in the request before finish_item() unblocks the sequence.
class apb_driver extends apb_master_driver;
    `uvm_component_utils(apb_driver)

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    virtual task wait_for_reset();
        wait (vif.PRESET_N === 1'b1);
    endtask

    virtual task get_and_drive();
        apb_master_seq_item item;
        forever begin
            seq_item_port.get_next_item(item);
            repeat (item.delay) @(posedge vif.PCLK);

            // Drive on falling edges so setup and access are stable at the DUT.
            @(negedge vif.PCLK);
            vif.PADDR   <= item.addr;
            vif.PWRITE  <= (item.apb_tr == apb_master_seq_item::WRITE);
            vif.PSEL    <= 1'b1;
            if (item.apb_tr == apb_master_seq_item::WRITE)
                vif.PWDATA <= item.data;

            @(negedge vif.PCLK);
            vif.PENABLE <= 1'b1;
            do @(posedge vif.PCLK); while (vif.PREADY !== 1'b1);
            if (item.apb_tr == apb_master_seq_item::READ)
                item.data = vif.PRDATA;

            @(negedge vif.PCLK);
            vif.PSEL    <= 1'b0;
            vif.PENABLE <= 1'b0;
            seq_item_port.item_done();
        end
    endtask
endclass
