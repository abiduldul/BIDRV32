`timescale 1ns/1ps

module tb_archtest;
    localparam int WORDS = 262144;

    logic clk, rstn, trap;
    logic [31:0] pc, instr, daddr, dwdata, drdata;
    logic [3:0]  dwstrb;
    logic        mmio;

    initial clk = 0;
    always #5 clk = ~clk;

    assign mmio = (daddr >= 32'h1000_0000);

    bidrv32 cpu (
        .clk(clk), .rstn(rstn),
        .pc(pc), .instr(instr),
        .dmem_addr(daddr), .dmem_wdata(dwdata), .dmem_wstrb(dwstrb), .dmem_rdata(drdata),
        .trap(trap)
    );
    irom #(.WORDS(WORDS)) rom (.addr(pc), .instr(instr));
    dmem #(.WORDS(WORDS)) ram (.clk(clk), .addr(daddr), .wdata(dwdata),
                               .wstrb(mmio ? 4'b0000 : dwstrb), .rdata(drdata));

    logic [31:0] result;
    int          cycles;
    always @(posedge clk)
        if (!rstn) begin result <= 0; cycles <= 0; end
        else begin
            cycles <= cycles + 1;
            if (mmio && dwstrb != 0) case (daddr)
                32'h1000_0000: $write("%c", dwdata[7:0]);
                32'h2000_0000: result <= dwdata;
                default: begin $display("\nRESULT FAIL: write to unmapped address %h", daddr); $finish; end
            endcase
        end

    string hexfile;
    initial begin
        void'($value$plusargs("hex=%s", hexfile));
        $readmemh(hexfile, rom.mem);
        $readmemh(hexfile, ram.mem);
        rstn = 0;
        repeat (2) @(negedge clk);
        rstn = 1;
        while (trap !== 1'b1 && cycles < 100000) @(negedge clk);
        if (trap === 1'b1 && instr === 32'h0000_0073 && result === 1)
            $display("\nRESULT PASS (%0d instructions)", cycles);
        else
            $display("\nRESULT FAIL: result=%h trap=%b pc=%h instr=%h after %0d cycles", result, trap, pc, instr, cycles);
        $finish;
    end
endmodule
