library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_top_layer_del_exe is
end tb_top_layer_del_exe;

architecture sim of tb_top_layer_del_exe is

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

    constant HDR : slv64_array(0 to 5) := (
        0 => x"4500006000000000",
        1 => x"4011000000000000",
        2 => x"0000000000000000",
        3 => x"0050000000000000",
        4 => x"0000000000000000",
        5 => x"0000000000000002"
    );

    -- ---------------------------------------------------------------
    -- ITCH payload: Delete Order (19 bytes) + Execute Order (31 bytes)
    --
    -- Delete Order:
    --   length prefix  = 0x0013 at PKT(0)[63:48]
    --   type           = 0x44 ('D') at PKT(0)[47:40]  -> msg_start_offset="010"
    --   locate         = 0x0003
    --   order_ref      = 0x0000000000000003
    --
    -- Execute Order:
    --   length prefix  = 0x001F at PKT(2)[23:8]
    --   type           = 0x45 ('E') at PKT(2)[7:0]    -> msg_start_offset="111"
    --   locate         = 0x0004
    --   order_ref      = 0x0000000000000004
    --   executed_shares = 0x000007D0 (2000)
    --   match_number   = 0x0000000000000005
    --
    -- Framer boundary: Delete Order is 19 bytes at offset 2.
    --   length_start_offset = (19+2) mod 8 = 5 = "101"
    --   threshold (+8>) fires at PKT(2), case "101" reads PKT(2)[23:8]=0x001F
    --   msg_valid for Execute fires with msg_start_offset="111"
    -- ---------------------------------------------------------------
    constant PKT : slv64_array(0 to 6) := (
        0 => x"0013440003000000",
        1 => x"0000000001000000",
        2 => x"0000000003001F45",
        3 => x"0004000000000000",
        4 => x"0002000000000000",
        5 => x"000400000007D000",
        6 => x"0000000000050000"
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
        -- Delete Order + Execute Order, no backpressure.
        --
        -- Expected:
        --   parsing_done='1' on HDR(5) cycle
        --   stream_drop stays '0'
        --   msg_valid (1st): offset="010", length=0x0013  (Delete)
        --   delete_order_en fires on dispatcher cycle
        --   del_order_valid fires with:
        --     locate=0x0003, order_ref=0x0000000000000003
        --
        --   msg_valid (2nd): offset="111", length=0x001F  (Execute)
        --   exec_order_en fires on dispatcher cycle
        --   exe_order_valid fires with:
        --     locate=0x0004, order_ref=0x0000000000000004
        --     executed_shares=0x000007D0, match_number=0x0000000000000005
        -- ================================================================
        report "=== Delete + Execute Orders ===" severity note;

        s_axis_tvalid <= '1';

        for i in 0 to 5 loop
            s_axis_tdata <= HDR(i);
            wait for CLK_PERIOD;
        end loop;

        for i in 0 to 6 loop
            s_axis_tdata <= PKT(i);
            wait for CLK_PERIOD;
        end loop;

        -- tlast_r inside each extractor delays reset by one extra cycle, so the
        -- final-word branch fires on this padding cycle and output fires on the
        -- tlast_r cycle without needing a second padding word.
        s_axis_tdata <= (others => '0');
        s_axis_tlast <= '1';
        wait for CLK_PERIOD;

        s_axis_tvalid <= '0';
        s_axis_tlast  <= '0';
        s_axis_tdata  <= (others => '0');
        wait for CLK_PERIOD * 15;

        report "=== done ===" severity note;
        wait;
    end process;

end sim;
