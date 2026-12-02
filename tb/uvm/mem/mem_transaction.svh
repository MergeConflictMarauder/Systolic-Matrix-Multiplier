typedef enum bit {READ, WRITE} mem_mode_e;
typedef logic [1:0][matmul_pkg::AWIDTH-1:0] mem_bank_addrs_t;
typedef matmul_pkg::vec_t [1:0] mem_bank_words_t;

// Both enabled banks transfer on the same clock edge.
class mem_seq_item extends uvm_sequence_item;
    `uvm_object_utils(mem_seq_item)

    mem_mode_e       dir;
    logic [1:0]      enable;
    mem_bank_addrs_t addr;
    mem_bank_words_t data;

    function new(string name = "mem_seq_item");
        super.new(name);
    endfunction
endclass

typedef uvm_sequencer #(mem_seq_item) mem_sequencer;

class mem_seq extends uvm_sequence #(mem_seq_item);
    `uvm_object_utils(mem_seq)

    function new(string name = "mem_seq");
        super.new(name);
    endfunction

    task body();
        forever begin
            req = mem_seq_item::type_id::create("req", , get_full_name());
            start_item(req);
            finish_item(req);
        end
    endtask
endclass
