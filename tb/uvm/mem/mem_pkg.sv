// Compile mem_if.sv before this package so its classes can use virtual mem_if.
package mem_pkg;
    import uvm_pkg::*;
    `include "uvm_macros.svh"

    `include "mem_transaction.svh"
    `include "mem_agent.svh"
endpackage
