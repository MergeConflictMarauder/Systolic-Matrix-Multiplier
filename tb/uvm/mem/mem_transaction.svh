typedef enum bit {
    MEM_READ,
    MEM_WRITE
} mem_mode_e;

typedef logic [matmul_pkg::NUM_MEM_BANKS-1:0] mem_bank_enable_t;
typedef logic [matmul_pkg::NUM_MEM_BANKS-1:0][matmul_pkg::AWIDTH-1:0] mem_bank_addresses_t;
typedef matmul_pkg::vec_t [matmul_pkg::NUM_MEM_BANKS-1:0] mem_bank_words_t;

// One transaction records all bank activity sampled on a single clock edge.
class mem_transaction extends uvm_sequence_item;
    `uvm_object_utils(mem_transaction)

    mem_mode_e          operation;
    mem_bank_enable_t   bank_enable;
    mem_bank_addresses_t bank_address;
    mem_bank_words_t    bank_data;

    function new(string name = "mem_transaction");
        super.new(name);
    endfunction
endclass

typedef uvm_sequencer #(mem_transaction) mem_sequencer;

// The DUT initiates requests, so this sequence only keeps transaction handles available.
// The driver fills each handle with the request it samples from the interface.
class mem_reactive_seq extends uvm_sequence #(mem_transaction);
    `uvm_object_utils(mem_reactive_seq)

    function new(string name = "mem_reactive_seq");
        super.new(name);
    endfunction

    task body();
        forever begin
            req = mem_transaction::type_id::create("req");
            start_item(req);
            finish_item(req);
        end
    endtask
endclass
