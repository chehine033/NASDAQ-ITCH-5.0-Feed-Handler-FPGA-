library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity top_layer is
port(
    clk   : in std_logic;
    reset : in std_logic;

    -------------------------------------------------------
    -- AXI stream input
    -------------------------------------------------------
    s_axis_tdata  : in  std_logic_vector(63 downto 0);
    s_axis_tvalid : in  std_logic;
    s_axis_tlast  : in  std_logic;
    s_axis_tready : out std_logic;

    downstream_ready : in std_logic;

    -------------------------------------------------------
    -- Framer outputs
    -------------------------------------------------------
    msg_valid        : out std_logic;
    msg_start_offset : out std_logic_vector(2 downto 0);
    msg_length       : out std_logic_vector(15 downto 0);
    msg_count        : out std_logic_vector(15 downto 0);
    framer_active    : out std_logic;

    -------------------------------------------------------
    -- Dispatcher enable outputs (observable)
    -------------------------------------------------------
    add_order_en     : out std_logic;
    delete_order_en  : out std_logic;
    cancel_order_en  : out std_logic;
    replace_order_en : out std_logic;
    exec_order_en    : out std_logic;

    -------------------------------------------------------
    -- UDP outputs
    -------------------------------------------------------
    parsing_done : out std_logic;
    stream_drop  : out std_logic;

    -------------------------------------------------------
    -- Add Order extractor outputs
    -------------------------------------------------------
    add_order_valid  : out std_logic;
    add_order_ref    : out std_logic_vector(63 downto 0);
    add_sid          : out std_logic;
    add_shares       : out std_logic_vector(31 downto 0);
    add_price        : out std_logic_vector(31 downto 0);
    add_stock        : out std_logic_vector(63 downto 0);
    add_locate       : out std_logic_vector(15 downto 0);

    -------------------------------------------------------
    -- Delete Order extractor outputs
    -------------------------------------------------------
    del_order_valid  : out std_logic;
    del_order_ref    : out std_logic_vector(63 downto 0);
    del_locate       : out std_logic_vector(15 downto 0);

    -------------------------------------------------------
    -- Cancel Order extractor outputs
    -------------------------------------------------------
    can_order_valid  : out std_logic;
    can_order_ref    : out std_logic_vector(63 downto 0);
    can_shares       : out std_logic_vector(31 downto 0);
    can_locate       : out std_logic_vector(15 downto 0);

    -------------------------------------------------------
    -- Replace Order extractor outputs
    -------------------------------------------------------
    rep_order_valid  : out std_logic;
    rep_old_ref      : out std_logic_vector(63 downto 0);
    rep_new_ref      : out std_logic_vector(63 downto 0);
    rep_shares       : out std_logic_vector(31 downto 0);
    rep_price        : out std_logic_vector(31 downto 0);

    -------------------------------------------------------
    -- Execute Order extractor outputs
    -------------------------------------------------------
    exe_order_valid  : out std_logic;
    exe_order_ref    : out std_logic_vector(63 downto 0);
    exe_shares       : out std_logic_vector(31 downto 0);
    exe_match_number : out std_logic_vector(63 downto 0);
    exe_locate       : out std_logic_vector(15 downto 0);

    -------------------------------------------------------
    -- UDP metadata outputs
    -------------------------------------------------------
    src_ip               : out std_logic_vector(31 downto 0);
    dst_ip               : out std_logic_vector(31 downto 0);
    src_port             : out std_logic_vector(15 downto 0);
    dst_port             : out std_logic_vector(15 downto 0);
    payload_length       : out std_logic_vector(15 downto 0);
    meta_mold_session_id : out std_logic_vector(79 downto 0);
    meta_mold_seq_num    : out std_logic_vector(63 downto 0);
    meta_mold_msg_count  : out std_logic_vector(15 downto 0)
);
end entity;

architecture rtl of top_layer is

    -------------------------------------------------------
    -- UDP / framer internal signals
    -------------------------------------------------------
    signal parsing_done_s         : std_logic;
    signal stream_drop_s          : std_logic;
    signal src_ip_s               : std_logic_vector(31 downto 0);
    signal dst_ip_s               : std_logic_vector(31 downto 0);
    signal src_port_s             : std_logic_vector(15 downto 0);
    signal dst_port_s             : std_logic_vector(15 downto 0);
    signal payload_length_s       : std_logic_vector(15 downto 0);
    signal meta_mold_session_id_s : std_logic_vector(79 downto 0);
    signal meta_mold_seq_num_s    : std_logic_vector(63 downto 0);
    signal meta_mold_msg_count_s  : std_logic_vector(15 downto 0);

    signal msg_valid_s           : std_logic;
    signal msg_start_offset_s    : std_logic_vector(2 downto 0);
    signal msg_length_s          : std_logic_vector(15 downto 0);
    signal msg_count_s           : std_logic_vector(15 downto 0);
    signal framer_active_s       : std_logic;

    -------------------------------------------------------
    -- 1-cycle delayed stream
    -- Framer/UDP see the raw stream and produce registered
    -- outputs (msg_valid, msg_start_offset) one cycle later.
    -- Feeding this same delayed word to the dispatcher and
    -- all extractors keeps the type-byte word aligned with
    -- msg_valid=1 at the dispatcher, and the dispatcher's
    -- registered enables aligned with that same word at the
    -- extractors.
    -------------------------------------------------------
    signal tdata_d   : std_logic_vector(63 downto 0) := (others => '0');
    signal tvalid_d  : std_logic                     := '0';
    signal tlast_d   : std_logic                     := '0';

    -------------------------------------------------------
    -- Dispatcher outputs (internal)
    -------------------------------------------------------
    signal add_order_en_s     : std_logic;
    signal delete_order_en_s  : std_logic;
    signal cancel_order_en_s  : std_logic;
    signal replace_order_en_s : std_logic;
    signal exec_order_en_s    : std_logic;

begin

    -------------------------------------------------------
    -- Stream delay register
    -------------------------------------------------------
    process(clk)
    begin
        if rising_edge(clk) then
            if reset = '1' then
                tdata_d  <= (others => '0');
                tvalid_d <= '0';
                tlast_d  <= '0';
            elsif downstream_ready = '1' then
                tdata_d  <= s_axis_tdata;
                tvalid_d <= s_axis_tvalid;
                tlast_d  <= s_axis_tlast;
            end if;
        end if;
    end process;

    -------------------------------------------------------
    -- UDP HEADER PARSER  (raw stream)
    -------------------------------------------------------
    u_udp : entity work.udpheader_parser
    port map(
        clk   => clk,
        reset => reset,

        s_axis_tdata  => s_axis_tdata,
        s_axis_tvalid => s_axis_tvalid,
        s_axis_tready => s_axis_tready,
        s_axis_tlast  => s_axis_tlast,

        downstream_ready => downstream_ready,

        cfg_target_ip   => (others => '0'),
        cfg_target_port => (others => '0'),

        parsing_done => parsing_done_s,
        stream_drop  => stream_drop_s,

        dst_ip         => dst_ip_s,
        src_ip         => src_ip_s,
        dst_port       => dst_port_s,
        src_port       => src_port_s,
        payload_length => payload_length_s,

        meta_mold_session_id => meta_mold_session_id_s,
        meta_mold_seq_num    => meta_mold_seq_num_s,
        meta_mold_msg_count  => meta_mold_msg_count_s
    );

    -------------------------------------------------------
    -- FRAMER  (raw stream)
    -------------------------------------------------------
    u_framer : entity work.message_framer
    port map(
        clk   => clk,
        reset => reset,

        s_axis_tdata  => s_axis_tdata,
        s_axis_tvalid => s_axis_tvalid,
        s_axis_tlast  => s_axis_tlast,
        s_axis_tready => open,

        downstream_ready => downstream_ready,

        parsing_done        => parsing_done_s,
        stream_drop         => stream_drop_s,
        meta_mold_msg_count => meta_mold_msg_count_s,

        msg_valid          => msg_valid_s,
        msg_start_offset   => msg_start_offset_s,
        msg_length         => msg_length_s,
        msg_count_reg_port => msg_count_s,
        framer_active      => framer_active_s
    );

    -------------------------------------------------------
    -- DISPATCHER  (1-cycle delayed stream)
    -------------------------------------------------------
    u_disp : entity work.itch_dispatcher
    port map(
        s_axis_tdata     => tdata_d,
        s_axis_tvalid    => tvalid_d,
        s_axis_tready    => open,
        downstream_ready => downstream_ready,

        msg_valid        => msg_valid_s,
        msg_start_offset => msg_start_offset_s,

        add_order_en     => add_order_en_s,
        delete_order_en  => delete_order_en_s,
        cancel_order_en  => cancel_order_en_s,
        replace_order_en => replace_order_en_s,
        exec_order_en    => exec_order_en_s
    );

    -------------------------------------------------------
    -- ADD ORDER EXTRACTOR  (1-cycle delayed stream)
    -------------------------------------------------------
    u_add : entity work.AddOrderExtractor
    port map(
        clk   => clk,
        reset => reset,

        s_axis_tdata     => tdata_d,
        s_axis_tvalid    => tvalid_d,
        s_axis_tlast     => tlast_d,
        s_axis_tready    => open,
        downstream_ready => downstream_ready,

        msg_valid        => msg_valid_s,
        msg_start_offset => msg_start_offset_s,

        add_order_en     => add_order_en_s,

        add_order_valid  => add_order_valid,
        order_ref        => add_order_ref,
        sid              => add_sid,
        shares           => add_shares,
        price            => add_price,
        stock            => add_stock,
        locate           => add_locate
    );

    -------------------------------------------------------
    -- DELETE ORDER EXTRACTOR  (1-cycle delayed stream)
    -------------------------------------------------------
    u_del : entity work.DeleteOrderExtractor
    port map(
        clk   => clk,
        reset => reset,

        s_axis_tdata     => tdata_d,
        s_axis_tvalid    => tvalid_d,
        s_axis_tlast     => tlast_d,
        s_axis_tready    => open,
        downstream_ready => downstream_ready,

        msg_valid        => msg_valid_s,
        msg_start_offset => msg_start_offset_s,

        delete_order_en    => delete_order_en_s,

        delete_order_valid => del_order_valid,
        order_ref          => del_order_ref,
        locate             => del_locate
    );

    -------------------------------------------------------
    -- CANCEL ORDER EXTRACTOR  (1-cycle delayed stream)
    -------------------------------------------------------
    u_can : entity work.CancelOrderExtractor
    port map(
        clk   => clk,
        reset => reset,

        s_axis_tdata     => tdata_d,
        s_axis_tvalid    => tvalid_d,
        s_axis_tlast     => tlast_d,
        s_axis_tready    => open,
        downstream_ready => downstream_ready,

        msg_valid        => msg_valid_s,
        msg_start_offset => msg_start_offset_s,

        cancel_order_en    => cancel_order_en_s,

        cancel_order_valid => can_order_valid,
        order_ref          => can_order_ref,
        cancelled_shares   => can_shares,
        locate             => can_locate
    );

    -------------------------------------------------------
    -- REPLACE ORDER EXTRACTOR  (1-cycle delayed stream)
    -------------------------------------------------------
    u_rep : entity work.ReplaceOrderExtractor
    port map(
        clk   => clk,
        reset => reset,

        s_axis_tdata     => tdata_d,
        s_axis_tvalid    => tvalid_d,
        s_axis_tlast     => tlast_d,
        s_axis_tready    => open,
        downstream_ready => downstream_ready,

        msg_valid        => msg_valid_s,
        msg_start_offset => msg_start_offset_s,

        replace_order_en    => replace_order_en_s,

        replace_order_valid => rep_order_valid,
        old_order_ref       => rep_old_ref,
        new_order_ref       => rep_new_ref,
        shares              => rep_shares,
        price               => rep_price
    );

    -------------------------------------------------------
    -- EXECUTE ORDER EXTRACTOR  (1-cycle delayed stream)
    -------------------------------------------------------
    u_exe : entity work.ExecuteOrderExtractor
    port map(
        clk   => clk,
        reset => reset,

        s_axis_tdata     => tdata_d,
        s_axis_tvalid    => tvalid_d,
        s_axis_tlast     => tlast_d,
        s_axis_tready    => open,
        downstream_ready => downstream_ready,

        msg_valid        => msg_valid_s,
        msg_start_offset => msg_start_offset_s,

        execute_order_en    => exec_order_en_s,

        execute_order_valid => exe_order_valid,
        order_ref           => exe_order_ref,
        executed_shares     => exe_shares,
        match_number        => exe_match_number,
        locate              => exe_locate
    );

    -------------------------------------------------------
    -- Output assignments
    -------------------------------------------------------
    parsing_done <= parsing_done_s;
    stream_drop  <= stream_drop_s;

    src_ip               <= src_ip_s;
    dst_ip               <= dst_ip_s;
    src_port             <= src_port_s;
    dst_port             <= dst_port_s;
    payload_length       <= payload_length_s;
    meta_mold_session_id <= meta_mold_session_id_s;
    meta_mold_seq_num    <= meta_mold_seq_num_s;
    meta_mold_msg_count  <= meta_mold_msg_count_s;

    msg_valid        <= msg_valid_s;
    msg_start_offset <= msg_start_offset_s;
    msg_length       <= msg_length_s;
    msg_count        <= msg_count_s;
    framer_active    <= framer_active_s;

    add_order_en     <= add_order_en_s;
    delete_order_en  <= delete_order_en_s;
    cancel_order_en  <= cancel_order_en_s;
    replace_order_en <= replace_order_en_s;
    exec_order_en    <= exec_order_en_s;

end architecture;
