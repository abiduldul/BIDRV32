`timescale 1ns/1ps

// Testbench untuk riscv-tests. Core ini Harvard (irom dan dmem terpisah),
// jadi image yang sama dimuat ke keduanya supaya bagian .data bisa dibaca.
module tb_compliance;

    localparam int WORDS = 16384;              // 64 KB

    logic clk, rstn, trap;
    logic [31:0] pc, instr, daddr, dwdata, drdata;
    logic [3:0]  dwstrb;

    initial clk = 0;
    always #5 clk = ~clk;

    bidrv32 cpu (
        .clk(clk), .rstn(rstn),
        .pc(pc), .instr(instr),
        .dmem_addr(daddr), .dmem_wdata(dwdata), .dmem_wstrb(dwstrb), .dmem_rdata(drdata),
        .trap(trap)
    );
    irom #(.WORDS(WORDS)) rom (.addr(pc), .instr(instr));
    dmem #(.WORDS(WORDS)) ram (.clk(clk), .addr(daddr), .wdata(dwdata), .wstrb(dwstrb), .rdata(drdata));

    string hexfile;
    int    cycles;

    initial begin
        if (!$value$plusargs("hex=%s", hexfile)) begin
            $display("FAIL: beri +hex=<berkas>");
            $finish;
        end
        $readmemh(hexfile, rom.mem);
        $readmemh(hexfile, ram.mem);

        rstn = 0;
        repeat (2) @(negedge clk);
        rstn = 1;

        for (cycles = 0; cycles < 200000 && trap !== 1'b1; cycles++)
            @(negedge clk);

        if (trap !== 1'b1)
            $display("FAIL: tidak selesai (pc=%h)", pc);
        else if (instr !== 32'h00000073)
            $display("FAIL: trap tak terduga di pc=%h instr=%h", pc, instr);
        else if (cpu.regs[10] !== 32'd0)
            $display("FAIL: uji nomor %0d", cpu.regs[10] >> 1);
        else
            $display("PASS (%0d siklus)", cycles);
        $finish;
    end

endmodule
