`timescale 1ns/1ps

// BIDRV32 di Microphase Z7-Lite 7020, clock 50 MHz langsung dari osilator papan.
//   PL_LED1 menyala            : semua uji lulus
//   PL_LED2 berkedip           : clock berjalan, tidak ada kegagalan
//   PL_LED2 menyala terus      : ada uji yang gagal, atau CPU berhenti tanpa hasil
//   PL_KEY1 ditekan            : ulangi dari awal
// LED menyala bila pinnya 0; tombol bernilai 0 bila ditekan.
module z7lite_top (
    input  logic PL_CLK_50M,
    input  logic PL_KEY1,
    output logic PL_LED1,
    output logic PL_LED2
);
    logic clk;
    assign clk = PL_CLK_50M;

    logic [1:0] key_sync = 2'b00;
    logic [7:0] rst_cnt  = 8'd0;
    logic       rstn     = 1'b0;

    always_ff @(posedge clk) begin
        key_sync <= {key_sync[0], PL_KEY1};
        if (!key_sync[1])            rst_cnt <= 8'd0;
        else if (rst_cnt != 8'hFF)   rst_cnt <= rst_cnt + 8'd1;
        rstn <= (rst_cnt == 8'hFF);
    end

    logic [31:0] pc, instr, daddr, dwdata, drdata;
    logic [3:0]  dwstrb;
    logic        trap, io;

    bidrv32 cpu (
        .clk(clk), 
        .rstn(rstn),
        .pc(pc), 
        .instr(instr),
        .dmem_addr(daddr), 
        .dmem_wdata(dwdata), 
        .dmem_wstrb(dwstrb), 
        .dmem_rdata(drdata),
        .trap(trap)
    );

    irom #(.WORDS(1024), .INIT_FILE("selftest.hex")) rom (.addr(pc), .instr(instr));

    assign io = (daddr[31:28] == 4'h1);
    dmem #(.WORDS(1024)) ram (.clk(clk), .addr(daddr), .wdata(dwdata),
                              .wstrb(io ? 4'b0000 : dwstrb), .rdata(drdata));

    logic [1:0]  result;                    
    logic [24:0] blink;
    logic        pass, bad;
    
    always_ff @(posedge clk) begin
        if (!rstn)                       result <= 2'd0;
        else if (io && dwstrb == 4'hF)   result <= dwdata[1:0];
        blink <= rstn ? blink + 25'd1 : 25'd0;
        pass  <= rstn && trap && (result == 2'd1);
        bad   <= rstn && trap && (result != 2'd1);
    end

    assign PL_LED1 = !pass;
    assign PL_LED2 = !(bad || blink[24]);
endmodule
