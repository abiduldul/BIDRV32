`timescale 1ns/1ps

// Testbench yang memeriksa sendiri.
// Program uji mengakhiri diri dengan ECALL, dengan a0 = 0 bila lulus
// atau a0 = nomor pemeriksaan yang gagal.
//   vvp sim.vvp +hex=program.hex
// Untuk uji acak: +data=<hex> mengisi data memory, +trace mencetak efek tiap
// instruksi serta isi akhir register dan memori.
module tb_top;

    logic clk, rstn, trap;
    logic [31:0] pc, instr;
    logic [31:0] daddr, dwdata, drdata;
    logic [3:0]  dwstrb;

    initial clk = 0;
    always #5 clk = ~clk;          // 100 MHz

    bidrv32 cpu (
        .clk(clk), .rstn(rstn),
        .pc(pc), .instr(instr),
        .dmem_addr(daddr), .dmem_wdata(dwdata), .dmem_wstrb(dwstrb), .dmem_rdata(drdata),
        .trap(trap)
    );
    irom rom (.addr(pc), .instr(instr));
    dmem ram (.clk(clk), .addr(daddr), .wdata(dwdata), .wstrb(dwstrb), .rdata(drdata));

    string hexfile, datafile;
    int    cycles;
    logic  trace;

    // Tepat sebelum tepi clock, semua sinyal masih milik instruksi yang sedang selesai.
    always @(posedge clk)
        if (trace && rstn && !trap)
            $display("T %h %h %b %0d %h %b %b %h %h", pc, instr, cpu.reg_we, cpu.rd, cpu.wd,
                     cpu.mem_read, dwstrb, daddr, dwdata);

    initial begin
        if (!$value$plusargs("hex=%s", hexfile)) begin
            $display("FAIL: beri +hex=<berkas>");
            $finish;
        end
        $readmemh(hexfile, rom.mem);
        if ($value$plusargs("data=%s", datafile)) $readmemh(datafile, ram.mem);
        trace = $test$plusargs("trace");
        if ($test$plusargs("wave")) begin
            $dumpfile("wave.vcd");
            $dumpvars(0, tb_top);
        end

        rstn = 0;
        repeat (2) @(negedge clk);
        rstn = 1;

        for (cycles = 0; cycles < 20000 && trap !== 1'b1; cycles++)
            @(negedge clk);

        if (trap !== 1'b1)
            $display("FAIL: program tidak selesai (pc=%h)", pc);
        else if (instr !== 32'h00000073)
            $display("FAIL: trap tak terduga di pc=%h instr=%h", pc, instr);
        else if (cpu.regs[10] !== 32'd0)
            $display("FAIL: pemeriksaan nomor %0d", cpu.regs[10]);
        else
            $display("PASS (%0d siklus)", cycles);

        if (trace) begin
            repeat (3) @(negedge clk);         // setelah trap, state tidak boleh berubah lagi
            $display("END %b %h", trap, pc);
            for (int i = 0; i < 32; i++)   $display("REG %0d %h", i, cpu.regs[i]);
            for (int i = 0; i < 1024; i++) $display("MEM %0d %h", i, ram.mem[i]);
        end
        $finish;
    end

endmodule
