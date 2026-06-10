
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_itch_dispatcher is
end tb_itch_dispatcher;

architecture sim of tb_itch_dispatcher is

    ------------------------------------------------------------
    -- Component Declaration
    ------------------------------------------------------------
    component itch_dispatcher is
    port(
        s_axis_tdata     : in  std_logic_vector(63 downto 0);
        s_axis_tvalid    : in  std_logic;
        s_axis_tready    : out std_logic;
        downstream_ready : in  std_logic;
        msg_valid        : in  std_logic;
        msg_start_offset : in  std_logic_vector(2 downto 0);
        add_order_en     : out std_logic;
        delete_order_en  : out std_logic;
        cancel_order_en  : out std_logic;
        replace_order_en : out std_logic;
        exec_order_en    : out std_logic
    );
    end component;

    ------------------------------------------------------------
    -- Signals
    ------------------------------------------------------------
    signal s_axis_tdata     : std_logic_vector(63 downto 0) := (others => '0');
    signal s_axis_tvalid    : std_logic := '0';
    signal s_axis_tready    : std_logic;
    signal downstream_ready : std_logic := '1';
    signal msg_valid        : std_logic := '0';
    signal msg_start_offset : std_logic_vector(2 downto 0) := "000";
    signal add_order_en     : std_logic;
    signal delete_order_en  : std_logic;
    signal cancel_order_en  : std_logic;
    signal replace_order_en : std_logic;
    signal exec_order_en    : std_logic;

    constant CLK_PERIOD : time := 100 ps;

    ------------------------------------------------------------
    -- Helper: build a tdata word with a type byte at a given offset
    -- offset = which byte position (0=MSB, 7=LSB) holds the type byte
    ------------------------------------------------------------
    function make_tdata(type_byte : std_logic_vector(7 downto 0);
                        offset    : integer)
    return std_logic_vector is
        variable word : std_logic_vector(63 downto 0) := (others => '0');
    begin
        word(63 - offset*8 downto 56 - offset*8) := type_byte;
        return word;
    end function;

begin

    ------------------------------------------------------------
    -- UUT
    ------------------------------------------------------------
    uut: itch_dispatcher
    port map (
        s_axis_tdata     => s_axis_tdata,
        s_axis_tvalid    => s_axis_tvalid,
        s_axis_tready    => s_axis_tready,
        downstream_ready => downstream_ready,
        msg_valid        => msg_valid,
        msg_start_offset => msg_start_offset,
        add_order_en     => add_order_en,
        delete_order_en  => delete_order_en,
        cancel_order_en  => cancel_order_en,
        replace_order_en => replace_order_en,
        exec_order_en    => exec_order_en
    );

    ------------------------------------------------------------
    -- Stimulus ? purely combinational so no clock needed,
    -- just drive inputs and check outputs after a small delta
    ------------------------------------------------------------
    stim_proc: process
    begin

        --------------------------------------------------------
        -- SCENARIO 1: Add Order 'A' (0x41) at every offset
        -- Goal: confirm type_byte extraction works at all 8 positions
        --------------------------------------------------------
        report "=== SCENARIO 1: Add Order 'A' across all offsets ===" severity note;

        s_axis_tvalid    <= '1';
        downstream_ready <= '1';
        msg_valid        <= '1';

        for offset in 0 to 7 loop
            msg_start_offset <= std_logic_vector(to_unsigned(offset, 3));
            s_axis_tdata     <= make_tdata(x"41", offset);
            wait for CLK_PERIOD;
            assert add_order_en     = '1' report "FAIL: add_order_en not asserted at offset " & integer'image(offset) severity error;
            assert delete_order_en  = '0' report "FAIL: delete_order_en spurious at offset "  & integer'image(offset) severity error;
            assert cancel_order_en  = '0' report "FAIL: cancel_order_en spurious at offset "  & integer'image(offset) severity error;
            assert replace_order_en = '0' report "FAIL: replace_order_en spurious at offset " & integer'image(offset) severity error;
            assert exec_order_en    = '0' report "FAIL: exec_order_en spurious at offset "    & integer'image(offset) severity error;
        end loop;

        --------------------------------------------------------
        -- SCENARIO 2: Add Order + MPID 'F' (0x46) ? also maps to add_order_en
        --------------------------------------------------------
        report "=== SCENARIO 2: Add Order+MPID 'F' ===" severity note;

        msg_start_offset <= "010";
        s_axis_tdata     <= make_tdata(x"46", 2);
        wait for CLK_PERIOD;
        assert add_order_en = '1' report "FAIL: add_order_en not asserted for type F" severity error;

        --------------------------------------------------------
        -- SCENARIO 3: Delete Order 'D' (0x44)
        --------------------------------------------------------
        report "=== SCENARIO 3: Delete Order 'D' ===" severity note;

        msg_start_offset <= "011";
        s_axis_tdata     <= make_tdata(x"44", 3);
        wait for CLK_PERIOD;
        assert delete_order_en  = '1' report "FAIL: delete_order_en not asserted" severity error;
        assert add_order_en     = '0' report "FAIL: add_order_en spurious on D"   severity error;
        assert cancel_order_en  = '0' report "FAIL: cancel_order_en spurious on D" severity error;
        assert replace_order_en = '0' report "FAIL: replace_order_en spurious on D" severity error;
        assert exec_order_en    = '0' report "FAIL: exec_order_en spurious on D"   severity error;

        --------------------------------------------------------
        -- SCENARIO 4: Cancel Order 'X' (0x58)
        --------------------------------------------------------
        report "=== SCENARIO 4: Cancel Order 'X' ===" severity note;

        msg_start_offset <= "100";
        s_axis_tdata     <= make_tdata(x"58", 4);
        wait for CLK_PERIOD;
        assert cancel_order_en  = '1' report "FAIL: cancel_order_en not asserted" severity error;
        assert add_order_en     = '0' report "FAIL: add_order_en spurious on X"   severity error;
        assert delete_order_en  = '0' report "FAIL: delete_order_en spurious on X" severity error;
        assert replace_order_en = '0' report "FAIL: replace_order_en spurious on X" severity error;
        assert exec_order_en    = '0' report "FAIL: exec_order_en spurious on X"   severity error;

        --------------------------------------------------------
        -- SCENARIO 5: Replace Order 'U' (0x55)
        --------------------------------------------------------
        report "=== SCENARIO 5: Replace Order 'U' ===" severity note;

        msg_start_offset <= "101";
        s_axis_tdata     <= make_tdata(x"55", 5);
        wait for CLK_PERIOD;
        assert replace_order_en = '1' report "FAIL: replace_order_en not asserted" severity error;
        assert add_order_en     = '0' report "FAIL: add_order_en spurious on U"    severity error;
        assert delete_order_en  = '0' report "FAIL: delete_order_en spurious on U" severity error;
        assert cancel_order_en  = '0' report "FAIL: cancel_order_en spurious on U" severity error;
        assert exec_order_en    = '0' report "FAIL: exec_order_en spurious on U"   severity error;

        --------------------------------------------------------
        -- SCENARIO 6: Order Executed 'E' (0x45)
        --------------------------------------------------------
        report "=== SCENARIO 6: Order Executed 'E' ===" severity note;

        msg_start_offset <= "110";
        s_axis_tdata     <= make_tdata(x"45", 6);
        wait for CLK_PERIOD;
        assert exec_order_en    = '1' report "FAIL: exec_order_en not asserted for E" severity error;
        assert add_order_en     = '0' report "FAIL: add_order_en spurious on E"       severity error;

        --------------------------------------------------------
        -- SCENARIO 7: Order Executed w/ Price 'C' (0x43) ? also maps to exec_order_en
        --------------------------------------------------------
        report "=== SCENARIO 7: Order Executed w/ Price 'C' ===" severity note;

        msg_start_offset <= "111";
        s_axis_tdata     <= make_tdata(x"43", 7);
        wait for CLK_PERIOD;
        assert exec_order_en = '1' report "FAIL: exec_order_en not asserted for C" severity error;

        --------------------------------------------------------
        -- SCENARIO 8: Unknown type ? nothing should fire
        --------------------------------------------------------
        report "=== SCENARIO 8: Unknown type byte ===" severity note;

        msg_start_offset <= "000";
        s_axis_tdata     <= make_tdata(x"FF", 0);
        wait for CLK_PERIOD;
        assert add_order_en     = '0' report "FAIL: add_order_en spurious on unknown"     severity error;
        assert delete_order_en  = '0' report "FAIL: delete_order_en spurious on unknown"  severity error;
        assert cancel_order_en  = '0' report "FAIL: cancel_order_en spurious on unknown"  severity error;
        assert replace_order_en = '0' report "FAIL: replace_order_en spurious on unknown" severity error;
        assert exec_order_en    = '0' report "FAIL: exec_order_en spurious on unknown"    severity error;

        --------------------------------------------------------
        -- SCENARIO 9: msg_valid=0 suppresses everything
        --------------------------------------------------------
        report "=== SCENARIO 9: msg_valid=0 suppresses all enables ===" severity note;

        msg_valid        <= '0';
        msg_start_offset <= "010";
        s_axis_tdata     <= make_tdata(x"41", 2);  -- valid Add Order type
        wait for CLK_PERIOD;
        assert add_order_en = '0' report "FAIL: add_order_en fired with msg_valid=0" severity error;

        --------------------------------------------------------
        -- SCENARIO 10: tvalid=0 suppresses everything
        --------------------------------------------------------
        report "=== SCENARIO 10: tvalid=0 suppresses all enables ===" severity note;

        msg_valid        <= '1';
        s_axis_tvalid    <= '0';
        msg_start_offset <= "010";
        s_axis_tdata     <= make_tdata(x"41", 2);
        wait for CLK_PERIOD;
        assert add_order_en = '0' report "FAIL: add_order_en fired with tvalid=0" severity error;

        --------------------------------------------------------
        -- SCENARIO 11: downstream_ready=0 suppresses everything
        --------------------------------------------------------
        report "=== SCENARIO 11: downstream_ready=0 suppresses all enables ===" severity note;

        s_axis_tvalid    <= '1';
        downstream_ready <= '0';
        msg_start_offset <= "010";
        s_axis_tdata     <= make_tdata(x"41", 2);
        wait for CLK_PERIOD;
        assert add_order_en = '0' report "FAIL: add_order_en fired with downstream_ready=0" severity error;
        assert s_axis_tready = '0' report "FAIL: tready should follow downstream_ready"     severity error;

        --------------------------------------------------------
        -- SCENARIO 12: downstream_ready=1 tready follows it
        --------------------------------------------------------
        report "=== SCENARIO 12: tready follows downstream_ready ===" severity note;

        downstream_ready <= '1';
        wait for CLK_PERIOD;
        assert s_axis_tready = '1' report "FAIL: tready should be 1 when downstream_ready=1" severity error;

        report "=== Simulation complete ===" severity note;
        wait;
    end process;

end sim;