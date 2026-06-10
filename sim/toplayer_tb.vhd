library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_top_layer is
end tb_top_layer;

architecture sim of tb_top_layer is

    signal clk              : std_logic := '0';
    signal reset            : std_logic := '1';
    signal s_axis_tdata     : std_logic_vector(63 downto 0) := (others => '0');
    signal s_axis_tvalid    : std_logic := '0';
    signal s_axis_tlast     : std_logic := '0';
    signal s_axis_tready    : std_logic;
    signal downstream_ready : std_logic := '1';

    signal msg_valid        : std_logic;
    signal msg_start_offset : std_logic_vector(2 downto 0);
    signal msg_length       : std_logic_vector(15 downto 0);
    signal msg_count        : std_logic_vector(15 downto 0);
    signal framer_active    : std_logic;
    signal add_order_en     : std_logic;
    signal delete_order_en  : std_logic;
    signal cancel_order_en  : std_logic;
    signal replace_order_en : std_logic;
    signal exec_order_en    : std_logic;
    signal parsing_done     : std_logic;
    signal stream_drop      : std_logic;

    signal add_order_valid  : std_logic;
    signal add_order_ref    : std_logic_vector(63 downto 0);
    signal add_sid          : std_logic;
    signal add_shares       : std_logic_vector(31 downto 0);
    signal add_price        : std_logic_vector(31 downto 0);
    signal add_stock        : std_logic_vector(63 downto 0);
    signal add_locate       : std_logic_vector(15 downto 0);

    signal del_order_valid  : std_logic;
    signal del_order_ref    : std_logic_vector(63 downto 0);
    signal del_locate       : std_logic_vector(15 downto 0);

    signal can_order_valid  : std_logic;
    signal can_order_ref    : std_logic_vector(63 downto 0);
    signal can_shares       : std_logic_vector(31 downto 0);
    signal can_locate       : std_logic_vector(15 downto 0);

    signal rep_order_valid  : std_logic;
    signal rep_old_ref      : std_logic_vector(63 downto 0);
    signal rep_new_ref      : std_logic_vector(63 downto 0);
    signal rep_shares       : std_logic_vector(31 downto 0);
    signal rep_price        : std_logic_vector(31 downto 0);

    signal exe_order_valid  : std_logic;
    signal exe_order_ref    : std_logic_vector(63 downto 0);
    signal exe_shares       : std_logic_vector(31 downto 0);
    signal exe_match_number : std_logic_vector(63 downto 0);
    signal exe_locate       : std_logic_vector(15 downto 0);

    -- UDP metadata outputs
    signal src_ip               : std_logic_vector(31 downto 0);
    signal dst_ip               : std_logic_vector(31 downto 0);
    signal src_port             : std_logic_vector(15 downto 0);
    signal dst_port             : std_logic_vector(15 downto 0);
    signal payload_length       : std_logic_vector(15 downto 0);
    signal meta_mold_session_id : std_logic_vector(79 downto 0);
    signal meta_mold_seq_num    : std_logic_vector(63 downto 0);
    signal meta_mold_msg_count  : std_logic_vector(15 downto 0);

    constant CLK_PERIOD : time := 10 ns;

    type slv64_array is array (natural range <>) of std_logic_vector(63 downto 0);

    -- ---------------------------------------------------------------
    -- 6-word UDP/IP header: must pass the UDP parser filter.
    -- top_layer drives cfg_target_ip=0 and cfg_target_port=0, so:
    --   word0[59:56] = 0x5  (IPv4 IHL nibble)
    --   word1[55:48] = 0x11 (UDP protocol byte)
    --   word2[63:32] = 0x00000000 (dst_ip = 0)
    --   word2[15:0]  = 0x0000     (dst_port = 0)
    --
    -- MoldUDP64 header occupies bytes 28-47 (words 3-5):
    --   session_id (10B), seq_num (8B), msg_count (2B)
    -- word5[15:0] = msg_count -> 0x0002 for two Add Orders
    --
    -- parsing_done fires combinatorially once validcyclescounter(5)=1
    -- (after the 6th word is clocked), which is seen by the framer on
    -- the same cycle as HDR(5) / the first ITCH payload word (PKT(0)).
    -- Because the counter resets on that same edge, parsing_done is a
    -- 1-cycle pulse coincident with PKT(0) on s_axis_tdata.
    -- ---------------------------------------------------------------
    constant HDR : slv64_array(0 to 5) := (
        0 => x"4500006000000000",   -- IPv4, IHL=5 -> nibble[59:56]=5, len=96
        1 => x"4011000000000000",   -- TTL=64, proto=0x11, chk=0, src_ip=0
        2 => x"0000000000000000",   -- dst_ip=0, src_port=0, dst_port=0
        3 => x"0050000000000000",   -- UDP len=80, chk=0, mold session_id[0:3]=0
        4 => x"0000000000000000",   -- mold session_id[4:9]=0, seq_num[0:1]=0
        5 => x"0000000000000002"    -- seq_num[2:7]=0, msg_count=0x0002
    );

    -- ---------------------------------------------------------------
    -- 10-word ITCH payload: identical to messageframer_tb PKT(0..9).
    -- Two back-to-back Add Orders (36 bytes each).
    --
    -- Add Order 1 expected extractor output:
    --   locate    = 0x0001
    --   order_ref = 0x0000000000000001
    --   sid       = '0' (Buy, 'B')
    --   shares    = 0x000003E8 (1000)
    --   stock     = x"4141504C20202020" ("AAPL    ")
    --   price     = 0x000186A0 (100000)
    --
    -- Add Order 2 expected extractor output:
    --   locate    = 0x0002
    --   order_ref = 0x0000000000000002
    --   sid       = '1' (Sell, 'S')
    --   shares    = 0x000001F4 (500)
    --   stock     = x"4D53465420202020" ("MSFT    ")
    --   price     = 0x000F4240 (1000000)
    -- ---------------------------------------------------------------
    constant PKT : slv64_array(0 to 9) := (
        0 => x"0024410001000000",
        1 => x"0000000000000000",
        2 => x"0000000001420000",
        3 => x"03E84141504C2020",
        4 => x"2020000186A00024",
        5 => x"4100020000000000",
        6 => x"0000000000000000",
        7 => x"00000253000001F4",
        8 => x"4D53465420202020",
        9 => x"000F424000000000"
    );

begin

    dut : entity work.top_layer
    port map(
        clk              => clk,
        reset            => reset,
        s_axis_tdata     => s_axis_tdata,
        s_axis_tvalid    => s_axis_tvalid,
        s_axis_tlast     => s_axis_tlast,
        s_axis_tready    => s_axis_tready,
        downstream_ready => downstream_ready,
        msg_valid        => msg_valid,
        msg_start_offset => msg_start_offset,
        msg_length       => msg_length,
        msg_count        => msg_count,
        framer_active    => framer_active,
        add_order_en     => add_order_en,
        delete_order_en  => delete_order_en,
        cancel_order_en  => cancel_order_en,
        replace_order_en => replace_order_en,
        exec_order_en    => exec_order_en,
        parsing_done     => parsing_done,
        stream_drop      => stream_drop,
        add_order_valid  => add_order_valid,
        add_order_ref    => add_order_ref,
        add_sid          => add_sid,
        add_shares       => add_shares,
        add_price        => add_price,
        add_stock        => add_stock,
        add_locate       => add_locate,
        del_order_valid  => del_order_valid,
        del_order_ref    => del_order_ref,
        del_locate       => del_locate,
        can_order_valid  => can_order_valid,
        can_order_ref    => can_order_ref,
        can_shares       => can_shares,
        can_locate       => can_locate,
        rep_order_valid  => rep_order_valid,
        rep_old_ref      => rep_old_ref,
        rep_new_ref      => rep_new_ref,
        rep_shares       => rep_shares,
        rep_price        => rep_price,
        exe_order_valid  => exe_order_valid,
        exe_order_ref    => exe_order_ref,
        exe_shares       => exe_shares,
        exe_match_number => exe_match_number,
        exe_locate       => exe_locate,
        src_ip               => src_ip,
        dst_ip               => dst_ip,
        src_port             => src_port,
        dst_port             => dst_port,
        payload_length       => payload_length,
        meta_mold_session_id => meta_mold_session_id,
        meta_mold_seq_num    => meta_mold_seq_num,
        meta_mold_msg_count  => meta_mold_msg_count
    );

    clk <= not clk after CLK_PERIOD / 2;

    stim_proc : process
    begin

        reset <= '1';
        wait for CLK_PERIOD * 4;
        reset <= '0';
        wait until falling_edge(clk);

        -- ================================================================
        -- SCENARIO 1: Valid packet - two Add Orders, no backpressure.
        --
        -- Expected observations:
        --   parsing_done='1' for 1 cycle on HDR(5) (last header word)
        --   stream_drop stays '0' throughout
        --   msg_valid fires on word after PKT(0) with msg_start_offset="010"
        --   add_order_en fires on same cycle (dispatcher is combinational)
        --   add_order_valid fires ~4 cycles after msg_valid with:
        --     add_locate=0x0001, add_order_ref=0x01, add_shares=1000,
        --     add_price=0x000186A0, add_stock="AAPL    "
        --   Second msg_valid fires mid-packet (scenario6 boundary at PKT(4)/PKT(5))
        --   Second add_order_valid fires with locate=0x0002, stock="MSFT    "
        --   (extractor now decodes combinationally on the cycle cyclecounter=cyclenum,
        --    so both add_order_valid pulses are 1 cycle earlier than before)
        -- ================================================================
        report "=== SCENARIO 1: two Add Orders, full stack ===" severity note;

        s_axis_tvalid <= '1';

        for i in 0 to 5 loop
            s_axis_tdata <= HDR(i);
            wait for CLK_PERIOD;
        end loop;

        for i in 0 to 8 loop
            s_axis_tdata <= PKT(i);
            wait for CLK_PERIOD;
        end loop;

        s_axis_tdata <= PKT(9);
        s_axis_tlast <= '1';
        wait for CLK_PERIOD;

        s_axis_tvalid <= '0';
        s_axis_tlast  <= '0';
        s_axis_tdata  <= (others => '0');
        -- Wait long enough to see both add_order_valid pulses settle
        wait for CLK_PERIOD * 15;

        -- ================================================================
        -- SCENARIO 2: Filtered packet - wrong dst_ip triggers stream_drop.
        --
        -- No payload is sent: a dropped packet has nothing to deliver
        -- downstream. tlast fires on HDR(5) so the packet closes cleanly
        -- without ever activating the framer.
        --
        -- Expected observations:
        --   stream_drop='1' fires after HDR(2) replacement is clocked
        --   parsing_done stays '0' the entire packet
        --   framer_active stays '0'
        --   msg_valid, add_order_valid all stay '0'
        -- ================================================================
        report "=== SCENARIO 2: wrong dst_ip, stream_drop expected ===" severity note;

        s_axis_tvalid <= '1';

        s_axis_tdata <= HDR(0); wait for CLK_PERIOD;
        s_axis_tdata <= HDR(1); wait for CLK_PERIOD;
        -- dst_ip = 192.168.1.1 → filter fires
        s_axis_tdata <= x"C0A801010000C350"; wait for CLK_PERIOD;
        s_axis_tdata <= HDR(3); wait for CLK_PERIOD;
        s_axis_tdata <= HDR(4); wait for CLK_PERIOD;
        s_axis_tdata <= HDR(5);
        s_axis_tlast <= '1';
        wait for CLK_PERIOD;

        s_axis_tvalid <= '0';
        s_axis_tlast  <= '0';
        s_axis_tdata  <= (others => '0');
        wait for CLK_PERIOD * 5;

        -- ================================================================
        -- SCENARIO 3: tvalid stall mid-header, then completes normally.
        --
        -- Expected observations:
        --   UDP parser counter freezes while tvalid='0'
        --   parsing_done still fires correctly after header completes
        --   add_order_valid fires with correct data (same as scenario 1)
        -- ================================================================
        report "=== SCENARIO 3: tvalid stall during header ===" severity note;

        s_axis_tvalid <= '1';
        s_axis_tdata  <= HDR(0); wait for CLK_PERIOD;
        s_axis_tdata  <= HDR(1); wait for CLK_PERIOD;
        s_axis_tdata  <= HDR(2); wait for CLK_PERIOD;

        -- 3-cycle stall
        s_axis_tvalid <= '0';
        s_axis_tdata  <= (others => '0');
        wait for CLK_PERIOD * 3;

        s_axis_tvalid <= '1';
        for i in 3 to 5 loop
            s_axis_tdata <= HDR(i);
            wait for CLK_PERIOD;
        end loop;

        for i in 0 to 8 loop
            s_axis_tdata <= PKT(i);
            wait for CLK_PERIOD;
        end loop;

        s_axis_tdata <= PKT(9);
        s_axis_tlast <= '1';
        wait for CLK_PERIOD;

        s_axis_tvalid <= '0';
        s_axis_tlast  <= '0';
        s_axis_tdata  <= (others => '0');
        wait for CLK_PERIOD * 15;

        -- ================================================================
        -- SCENARIO 4: downstream_ready backpressure mid-payload.
        --
        -- Expected observations:
        --   All pipeline stages freeze while downstream_ready='0'
        --   add_order_valid fires with correct data after pressure releases
        -- ================================================================
        report "=== SCENARIO 4: downstream_ready backpressure ===" severity note;

        s_axis_tvalid <= '1';

        for i in 0 to 5 loop
            s_axis_tdata <= HDR(i);
            wait for CLK_PERIOD;
        end loop;

        -- Send first 3 ITCH payload words
        s_axis_tdata <= PKT(0); wait for CLK_PERIOD;
        s_axis_tdata <= PKT(1); wait for CLK_PERIOD;
        s_axis_tdata <= PKT(2); wait for CLK_PERIOD;

        -- Backpressure: hold PKT(3) stable while downstream_ready drops
        downstream_ready <= '0';
        s_axis_tdata     <= PKT(3);
        wait for CLK_PERIOD * 4;
        downstream_ready <= '1';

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
        wait for CLK_PERIOD * 15;

        report "=== Simulation complete ===" severity note;
        wait;
    end process;

end sim;
