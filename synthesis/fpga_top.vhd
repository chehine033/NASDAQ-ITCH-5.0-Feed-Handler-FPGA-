library ieee;
use ieee.std_logic_1164.all;
use ieee.std_logic_misc.all;

-------------------------------------------------------------------------
-- fpga_top
--
-- Synthesis-only top-level wrapper around top_layer.
--
-- top_layer exposes ~40 internal field/status outputs because in the
-- real system they'd connect to other on-chip blocks (order book,
-- strategy logic, etc.) that aren't built yet. Exposing all of them as
-- device pins is unrealistic and exceeds available I/O on any package.
--
-- This wrapper keeps the real external interface (AXI-stream in,
-- downstream_ready, clk/reset) as actual pins, and OR-reduces every
-- other top_layer output into a single status pin so the logic stays
-- intact for resource/timing analysis without consuming hundreds of
-- pins.
-------------------------------------------------------------------------

entity fpga_top is
port(
    clk   : in std_logic;
    reset : in std_logic;

    s_axis_tdata  : in  std_logic_vector(63 downto 0);
    s_axis_tvalid : in  std_logic;
    s_axis_tlast  : in  std_logic;
    s_axis_tready : out std_logic;

    downstream_ready : in std_logic;

    status_or : out std_logic
);
end entity;

architecture rtl of fpga_top is

    signal msg_valid_w           : std_logic;
    signal msg_start_offset_w    : std_logic_vector(2 downto 0);
    signal msg_length_w          : std_logic_vector(15 downto 0);
    signal msg_count_w           : std_logic_vector(15 downto 0);
    signal framer_active_w       : std_logic;

    signal add_order_en_w     : std_logic;
    signal delete_order_en_w  : std_logic;
    signal cancel_order_en_w  : std_logic;
    signal replace_order_en_w : std_logic;
    signal exec_order_en_w    : std_logic;

    signal parsing_done_w : std_logic;
    signal stream_drop_w  : std_logic;

    signal add_order_valid_w : std_logic;
    signal add_order_ref_w   : std_logic_vector(63 downto 0);
    signal add_sid_w         : std_logic;
    signal add_shares_w      : std_logic_vector(31 downto 0);
    signal add_price_w       : std_logic_vector(31 downto 0);
    signal add_stock_w       : std_logic_vector(63 downto 0);
    signal add_locate_w      : std_logic_vector(15 downto 0);

    signal del_order_valid_w : std_logic;
    signal del_order_ref_w   : std_logic_vector(63 downto 0);
    signal del_locate_w      : std_logic_vector(15 downto 0);

    signal can_order_valid_w : std_logic;
    signal can_order_ref_w   : std_logic_vector(63 downto 0);
    signal can_shares_w      : std_logic_vector(31 downto 0);
    signal can_locate_w      : std_logic_vector(15 downto 0);

    signal rep_order_valid_w : std_logic;
    signal rep_old_ref_w     : std_logic_vector(63 downto 0);
    signal rep_new_ref_w     : std_logic_vector(63 downto 0);
    signal rep_shares_w      : std_logic_vector(31 downto 0);
    signal rep_price_w       : std_logic_vector(31 downto 0);

    signal exe_order_valid_w  : std_logic;
    signal exe_order_ref_w    : std_logic_vector(63 downto 0);
    signal exe_shares_w       : std_logic_vector(31 downto 0);
    signal exe_match_number_w : std_logic_vector(63 downto 0);
    signal exe_locate_w       : std_logic_vector(15 downto 0);

    signal src_ip_w         : std_logic_vector(31 downto 0);
    signal dst_ip_w         : std_logic_vector(31 downto 0);
    signal src_port_w       : std_logic_vector(15 downto 0);
    signal dst_port_w       : std_logic_vector(15 downto 0);
    signal payload_length_w : std_logic_vector(15 downto 0);

    signal meta_mold_session_id_w : std_logic_vector(79 downto 0);
    signal meta_mold_seq_num_w    : std_logic_vector(63 downto 0);
    signal meta_mold_msg_count_w  : std_logic_vector(15 downto 0);

begin

    u_top : entity work.top_layer
    port map(
        clk   => clk,
        reset => reset,

        s_axis_tdata  => s_axis_tdata,
        s_axis_tvalid => s_axis_tvalid,
        s_axis_tlast  => s_axis_tlast,
        s_axis_tready => s_axis_tready,

        downstream_ready => downstream_ready,

        msg_valid        => msg_valid_w,
        msg_start_offset => msg_start_offset_w,
        msg_length       => msg_length_w,
        msg_count        => msg_count_w,
        framer_active    => framer_active_w,

        add_order_en     => add_order_en_w,
        delete_order_en  => delete_order_en_w,
        cancel_order_en  => cancel_order_en_w,
        replace_order_en => replace_order_en_w,
        exec_order_en    => exec_order_en_w,

        parsing_done => parsing_done_w,
        stream_drop  => stream_drop_w,

        add_order_valid => add_order_valid_w,
        add_order_ref   => add_order_ref_w,
        add_sid         => add_sid_w,
        add_shares      => add_shares_w,
        add_price       => add_price_w,
        add_stock       => add_stock_w,
        add_locate      => add_locate_w,

        del_order_valid => del_order_valid_w,
        del_order_ref   => del_order_ref_w,
        del_locate      => del_locate_w,

        can_order_valid => can_order_valid_w,
        can_order_ref   => can_order_ref_w,
        can_shares      => can_shares_w,
        can_locate      => can_locate_w,

        rep_order_valid => rep_order_valid_w,
        rep_old_ref     => rep_old_ref_w,
        rep_new_ref     => rep_new_ref_w,
        rep_shares      => rep_shares_w,
        rep_price       => rep_price_w,

        exe_order_valid  => exe_order_valid_w,
        exe_order_ref    => exe_order_ref_w,
        exe_shares       => exe_shares_w,
        exe_match_number => exe_match_number_w,
        exe_locate       => exe_locate_w,

        src_ip               => src_ip_w,
        dst_ip               => dst_ip_w,
        src_port             => src_port_w,
        dst_port             => dst_port_w,
        payload_length       => payload_length_w,
        meta_mold_session_id => meta_mold_session_id_w,
        meta_mold_seq_num    => meta_mold_seq_num_w,
        meta_mold_msg_count  => meta_mold_msg_count_w
    );

    -- OR-reduce every internal output into one pin so Quartus can't
    -- trim the logic as unused while keeping pin count realistic.
    status_or <= or_reduce(
        msg_valid_w & msg_start_offset_w & msg_length_w & msg_count_w & framer_active_w &
        add_order_en_w & delete_order_en_w & cancel_order_en_w & replace_order_en_w & exec_order_en_w &
        parsing_done_w & stream_drop_w &
        add_order_valid_w & add_order_ref_w & add_sid_w & add_shares_w & add_price_w & add_stock_w & add_locate_w &
        del_order_valid_w & del_order_ref_w & del_locate_w &
        can_order_valid_w & can_order_ref_w & can_shares_w & can_locate_w &
        rep_order_valid_w & rep_old_ref_w & rep_new_ref_w & rep_shares_w & rep_price_w &
        exe_order_valid_w & exe_order_ref_w & exe_shares_w & exe_match_number_w & exe_locate_w &
        src_ip_w & dst_ip_w & src_port_w & dst_port_w & payload_length_w &
        meta_mold_session_id_w & meta_mold_seq_num_w & meta_mold_msg_count_w
    );

end architecture;
