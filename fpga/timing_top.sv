`timescale 1ns/1ps

// Pembungkus untuk mengukur luas dan frekuensi: core + instruction memory + data memory.
// Semua jalur berawal dan berakhir di register atau memori, jadi hasil timing mewakili
// CPU lengkap. rom.hex diisi instruksi acak dari semua jenis supaya sintesis tidak
// membuang bagian CPU yang kebetulan tidak dipakai program.
module timing_top (
    input  logic clk,
    input  logic rstn,
    output logic trap
);
    logic [31:0] pc, instr, daddr, dwdata, drdata;
    logic [3:0]  dwstrb;
    logic        cpu_trap;

    (* keep_hierarchy = "yes" *) bidrv32 cpu (
        .clk(clk), .rstn(rstn),
        .pc(pc), .instr(instr),
        .dmem_addr(daddr), .dmem_wdata(dwdata), .dmem_wstrb(dwstrb), .dmem_rdata(drdata),
        .trap(cpu_trap)
    );
    (* keep_hierarchy = "yes" *) irom #(.WORDS(1024), .INIT_FILE("rom.hex")) rom (.addr(pc), .instr(instr));
    (* keep_hierarchy = "yes" *) dmem #(.WORDS(1024)) ram (.clk(clk), .addr(daddr), .wdata(dwdata), .wstrb(dwstrb), .rdata(drdata));

    always_ff @(posedge clk) trap <= cpu_trap;
endmodule
