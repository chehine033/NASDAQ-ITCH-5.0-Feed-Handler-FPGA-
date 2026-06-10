library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_message_framer is
end tb_message_framer;

architecture sim of tb_message_framer is

    signal clk                 : std_logic := '0';
    signal reset               : std_logic := '1';
    signal s_axis_tdata        : std_logic_vector(63 downto 0) := (others => '0');
    signal s_axis_tvalid       : std_logic := '0';
    signal s_axis_tlast        : std_logic := '0';
    signal s_axis_tready       : std_logic;
    signal downstream_ready    : std_logic := '1';
    signal parsing_done        : std_logic := '0';
    signal stream_drop         : std_logic := '0';
    signal meta_mold_msg_count : std_logic_vector(15 downto 0) := (others => '0');
    signal msg_valid           : std_logic;
    signal msg_start_offset    : std_logic_vector(2 downto 0);
    signal msg_length          : std_logic_vector(15 downto 0);
    signal msg_count_reg_port  : std_logic_vector(15 downto 0);
    signal framer_active       : std_logic;

    constant CLK_PERIOD : time := 10 ns;

    type slv64_array is array (natural range <>) of std_logic_vector(63 downto 0);

    -- ---------------------------------------------------------------
    -- Stream layout: two Add Orders (36 bytes each), back-to-back.
    --
    -- After parsing_done the MoldUDP payload is:
    --   [B0-B1]  msg1 length prefix = 0x0024 (36)
    --   [B2]     msg1 type  = 0x41 'A'
    --   [B3-B4]  locate     = 0x0001
    --   [B5-B6]  tracking   = 0x0000
    --   [B7-B12] timestamp  = 0x000000000000
    --   [B13-B20]order_ref  = 0x0000000000000001
    --   [B21]    side       = 0x42 'B'
    --   [B22-B25]shares     = 0x000003E8  (1000)
    --   [B26-B33]stock      = "AAPL    " = 0x4141504C20202020
    --   [B34-B37]price      = 0x000186A0  (100000)
    --   [B38-B39]msg2 length prefix = 0x0024 (36)
    --               ^ B38 = byte-6 of word4 => scenario6 fires
    --   [B40-B75]msg2: same structure, locate=0x0002, order_ref=2,
    --            side='S'=0x53, shares=500=0x1F4, stock="MSFT    ",
    --            price=1000000=0x000F4240
    --
    -- Expected framer behaviour:
    --   Cycle word0 : msg_valid=1, msg_start_offset="010", msg_length=0x0024
    --   Cycle word5 : msg_valid=1, msg_start_offset="000", msg_length=0x0024
    --                 (scenario6: length prefix straddled word4[15:0] -> fires
    --                  one cycle later on the scenario6 pipeline word = word5)
    -- ---------------------------------------------------------------

    -- 10 payload words (80 bytes total)
    constant PKT : slv64_array(0 to 9) := (
        -- Word 0 (parsing_done word):
        --   B0-B1 = len=0x0024, B2='A', B3=0x00, B4=0x01,
        --   B5=0x00, B6=0x00, B7=ts[47:40]=0x00
        0 => x"0024410001000000",

        -- Word 1: B8-B15  timestamp[39:0] + order_ref[63:48]
        1 => x"0000000000000000",

        -- Word 2: B16-B23  order_ref[39:0]=...0x01, side='B', shares hi
        --   B16=0x00,B17=0x00,B18=0x00,B19=0x00,
        --   B20=0x01(ord_ref lsb),B21=0x42(side),B22=0x00,B23=0x00
        2 => x"0000000001420000",

        -- Word 3: B24-B31  shares + stock[63:16]
        --   B24=0x03,B25=0xE8,B26='A',B27='A',B28='P',B29='L',B30=' ',B31=' '
        3 => x"03E84141504C2020",

        -- Word 4: B32-B39  stock tail + price + msg2 length prefix
        --   B32=' ',B33=' ',B34-B37=price=0x000186A0,B38=0x00,B39=0x24
        4 => x"2020000186A00024",

        -- Word 5 (scenario6 fires here -> msg_valid=1, offset="000"):
        --   msg2 B0='A', B1=0x00, B2=0x02(locate), B3-B4=tracking,
        --   B5-B7=timestamp start
        5 => x"4100020000000000",

        -- Word 6: msg2 B8-B15  timestamp tail + order_ref start
        6 => x"0000000000000000",

        -- Word 7: msg2 B16-B23  order_ref tail=0x02, side='S', shares hi
        --   B18=0x02,B19=0x53,B20=0x00,B21=0x00,B22=0x01,B23=0xF4
        7 => x"00000253000001F4",

        -- Word 8: msg2 B24-B31  stock = "MSFT    "
        8 => x"4D53465420202020",

        -- Word 9: msg2 B32-B35  price=0x000F4240, then padding (tlast here)
        9 => x"000F424000000000"
    );

    -- Delete Order (19 bytes) single-message packet used in Scenario 3.
    -- After parsing_done:
    --   B0-B1 = 0x0013 (19), B2='D'=0x44, B3-B4=locate=0x0003,
    --   B5-B6=tracking=0x0000, B7-B12=timestamp=0, B13-B20=order_ref=3
    --
    -- Expected: msg_valid=1 on word0, msg_start_offset="010", msg_length=0x0013
    constant DEL_PKT : slv64_array(0 to 2) := (
        0 => x"0013440003000000",   -- len=19,'D',locate=3,tracking,ts_hi
        1 => x"0000000000000000",   -- ts tail + order_ref[63:16]
        2 => x"0000000000000300"    -- order_ref[15:0]=0x0003, padding, tlast
    );

begin

    uut : entity work.message_framer
    port map (
        clk                 => clk,
        reset               => reset,
        s_axis_tdata        => s_axis_tdata,
        s_axis_tvalid       => s_axis_tvalid,
        s_axis_tlast        => s_axis_tlast,
        s_axis_tready       => s_axis_tready,
        downstream_ready    => downstream_ready,
        parsing_done        => parsing_done,
        stream_drop         => stream_drop,
        meta_mold_msg_count => meta_mold_msg_count,
        msg_valid           => msg_valid,
        msg_start_offset    => msg_start_offset,
        msg_length          => msg_length,
        msg_count_reg_port  => msg_count_reg_port,
        framer_active       => framer_active
    );

    clk <= not clk after CLK_PERIOD / 2;

    stim_proc: process
    begin

        -- ----------------------------------------------------------------
        -- Initial reset
        -- ----------------------------------------------------------------
        reset <= '1';
        wait for CLK_PERIOD * 4;
        reset <= '0';
        wait until falling_edge(clk);

        -- ================================================================
        -- SCENARIO 1: Two Add Orders (36 bytes each), no backpressure
        --
        -- Checks:
        --   - msg_valid fires on word0 with offset="010", length=0x0024
        --   - scenario6 path: msg_valid fires on word5 with offset="000"
        --   - framer_active stays high throughout
        --   - tlast resets framer cleanly
        -- ================================================================
        report "=== SCENARIO 1: two Add Orders, scenario6 boundary ===" severity note;

        meta_mold_msg_count <= x"0002";
        s_axis_tvalid       <= '1';

        -- Word 0: parsing_done fires on this cycle together with the word
        s_axis_tdata <= PKT(0);
        parsing_done <= '1';
        wait for CLK_PERIOD;
        parsing_done <= '0';

        -- Words 1-8: body of both messages
        for i in 1 to 8 loop
            s_axis_tdata <= PKT(i);
            wait for CLK_PERIOD;
        end loop;

        -- Word 9: last word, assert tlast
        s_axis_tdata <= PKT(9);
        s_axis_tlast <= '1';
        wait for CLK_PERIOD;

        s_axis_tvalid <= '0';
        s_axis_tlast  <= '0';
        s_axis_tdata  <= (others => '0');
        wait for CLK_PERIOD * 5;

        -- ================================================================
        -- SCENARIO 2: Two Add Orders with tvalid dropout mid-message
        --
        -- Checks:
        --   - framer freezes (no counter update, no spurious msg_valid)
        --     while tvalid='0'
        --   - resumes correctly after tvalid returns
        -- ================================================================
        report "=== SCENARIO 2: tvalid stall mid msg1 ===" severity note;

        meta_mold_msg_count <= x"0002";
        s_axis_tvalid       <= '1';

        s_axis_tdata <= PKT(0);
        parsing_done <= '1';
        wait for CLK_PERIOD;
        parsing_done <= '0';

        s_axis_tdata <= PKT(1); wait for CLK_PERIOD;
        s_axis_tdata <= PKT(2); wait for CLK_PERIOD;

        -- Upstream stall for 3 cycles
        s_axis_tvalid <= '0';
        s_axis_tdata  <= (others => '0');
        wait for CLK_PERIOD * 3;

        -- Resume
        s_axis_tvalid <= '1';
        for i in 3 to 8 loop
            s_axis_tdata <= PKT(i);
            wait for CLK_PERIOD;
        end loop;

        s_axis_tdata <= PKT(9);
        s_axis_tlast <= '1';
        wait for CLK_PERIOD;

        s_axis_tvalid <= '0';
        s_axis_tlast  <= '0';
        s_axis_tdata  <= (others => '0');
        wait for CLK_PERIOD * 5;

        -- ================================================================
        -- SCENARIO 3: downstream_ready backpressure mid-message
        --
        -- Checks:
        --   - framer freezes when downstream_ready='0'
        --   - resumes cleanly when downstream_ready returns high
        -- ================================================================
        report "=== SCENARIO 3: downstream_ready backpressure ===" severity note;

        meta_mold_msg_count <= x"0002";
        s_axis_tvalid       <= '1';

        s_axis_tdata <= PKT(0);
        parsing_done <= '1';
        wait for CLK_PERIOD;
        parsing_done <= '0';

        s_axis_tdata <= PKT(1); wait for CLK_PERIOD;
        s_axis_tdata <= PKT(2); wait for CLK_PERIOD;

        -- Downstream stall: hold data stable while ready drops
        downstream_ready <= '0';
        s_axis_tdata     <= PKT(3);
        wait for CLK_PERIOD * 4;
        downstream_ready <= '1';

        -- Continue from word 3 onward
        for i in 3 to 8 loop
            s_axis_tdata <= PKT(i);
            wait for CLK_PERIOD;
        end loop;

        s_axis_tdata <= PKT(9);
        s_axis_tlast <= '1';
        wait for CLK_PERIOD;

        s_axis_tvalid <= '0';
        s_axis_tlast  <= '0';
        s_axis_tdata  <= (others => '0');
        wait for CLK_PERIOD * 5;

        -- ================================================================
        -- SCENARIO 4: stream_drop asserted — msg_valid must stay '0'
        --
        -- Checks:
        --   - framer ignores all input when stream_drop='1'
        --   - msg_valid never fires for the duration of the packet
        -- ================================================================
        report "=== SCENARIO 4: stream_drop, expect no msg_valid ===" severity note;

        meta_mold_msg_count <= x"0002";
        s_axis_tvalid       <= '1';
        stream_drop         <= '1';

        s_axis_tdata <= PKT(0);
        parsing_done <= '1';
        wait for CLK_PERIOD;
        parsing_done <= '0';

        for i in 1 to 8 loop
            s_axis_tdata <= PKT(i);
            wait for CLK_PERIOD;
        end loop;

        s_axis_tdata <= PKT(9);
        s_axis_tlast <= '1';
        wait for CLK_PERIOD;

        s_axis_tvalid <= '0';
        s_axis_tlast  <= '0';
        s_axis_tdata  <= (others => '0');
        stream_drop   <= '0';
        wait for CLK_PERIOD * 5;

        -- ================================================================
        -- SCENARIO 5: Reset mid-message, then clean single Delete Order
        --
        -- Checks:
        --   - reset clears framer state immediately
        --   - framer correctly handles a short (19-byte) Delete Order
        --     after reset, exercising msg_start_offset="010" -> "101"
        --     counter path (counter hits 22 >= 19 on word2)
        -- ================================================================
        report "=== SCENARIO 5: reset mid-msg, then single Delete Order ===" severity note;

        meta_mold_msg_count <= x"0001";
        s_axis_tvalid       <= '1';

        -- Start sending PKT but assert reset on word2
        s_axis_tdata <= PKT(0);
        parsing_done <= '1';
        wait for CLK_PERIOD;
        parsing_done <= '0';

        s_axis_tdata <= PKT(1); wait for CLK_PERIOD;

        -- Reset fires mid-message
        reset        <= '1';
        s_axis_tdata <= PKT(2);
        wait for CLK_PERIOD;
        reset        <= '0';

        s_axis_tvalid <= '0';
        s_axis_tdata  <= (others => '0');
        wait for CLK_PERIOD * 3;

        -- Now send a clean Delete Order packet
        s_axis_tvalid <= '1';

        s_axis_tdata <= DEL_PKT(0);
        parsing_done <= '1';
        wait for CLK_PERIOD;
        parsing_done <= '0';

        s_axis_tdata <= DEL_PKT(1); wait for CLK_PERIOD;

        s_axis_tdata <= DEL_PKT(2);
        s_axis_tlast <= '1';
        wait for CLK_PERIOD;

        s_axis_tvalid <= '0';
        s_axis_tlast  <= '0';
        s_axis_tdata  <= (others => '0');
        wait for CLK_PERIOD * 5;

        report "=== Simulation complete ===" severity note;
        wait;
    end process;

end sim;
