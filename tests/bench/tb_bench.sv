`timescale 1ns/1ps

// Testbench program C: memori 128 KB, konsol, dan pencacah siklus.
module tb_bench;
    localparam int WORDS = 32768;

    logic clk, rstn, trap;
    logic [31:0] pc, instr, daddr, dwdata, ram_rdata, drdata;
    logic [3:0]  dwstrb;
    logic        mmio;

    initial clk = 0;
    always #5 clk = ~clk;

    assign mmio   = daddr[31:28] == 4'h1;
    assign drdata = mmio ? cycle : ram_rdata;

    bidrv32 cpu (
        .clk(clk), .rstn(rstn),
        .pc(pc), .instr(instr),
        .dmem_addr(daddr), .dmem_wdata(dwdata), .dmem_wstrb(dwstrb), .dmem_rdata(drdata),
        .trap(trap)
    );
    irom #(.WORDS(WORDS)) rom (.addr(pc), .instr(instr));
    dmem #(.WORDS(WORDS)) ram (.clk(clk), .addr(daddr), .wdata(dwdata),
                               .wstrb(mmio ? 4'b0 : dwstrb), .rdata(ram_rdata));

    logic [31:0] cycle, start, measured;
    always @(posedge clk) begin
        if (!rstn) begin cycle <= 0; start <= 0; measured <= 0; end
        else begin
            cycle <= cycle + 1;
            if (mmio && dwstrb != 0) case (daddr[3:0])
                4'h0: $write("%c", dwdata[7:0]);
                4'h8: if (dwdata[0]) start <= cycle; else measured <= cycle - start;
            endcase
        end
    end

    string hexfile;
    initial begin
        void'($value$plusargs("hex=%s", hexfile));
        $readmemh(hexfile, rom.mem);
        $readmemh(hexfile, ram.mem);
        rstn = 0;
        repeat (2) @(negedge clk);
        rstn = 1;
        while (trap !== 1'b1 && cycle < 5000000) @(negedge clk);
        if (trap === 1'b1 && instr === 32'h00000073 && cpu.regs[10] === 0)
            $display("\nPASS siklus_terukur=%0d total=%0d", measured, cycle);
        else
            $display("\nFAIL pc=%h instr=%h a0=%0d siklus=%0d", pc, instr, cpu.regs[10], cycle);
        $finish;
    end
endmodule
