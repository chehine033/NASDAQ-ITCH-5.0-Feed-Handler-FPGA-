library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity ReplaceOrderExtractor is
port (
    clk                  : in  std_logic;
    reset                : in  std_logic;
    s_axis_tdata         : in  std_logic_vector(63 downto 0);
    s_axis_tvalid        : in  std_logic;
    s_axis_tlast         : in  std_logic;
    s_axis_tready        : out std_logic;
    downstream_ready     : in  std_logic;
    msg_valid            : in  std_logic;
    msg_start_offset     : in  std_logic_vector(2 downto 0);
    replace_order_en     : in  std_logic;
    replace_order_valid  : out std_logic;
    old_order_ref        : out std_logic_vector(63 downto 0);
    new_order_ref        : out std_logic_vector(63 downto 0);
    shares               : out std_logic_vector(31 downto 0);
    price                : out std_logic_vector(31 downto 0)
);
end ReplaceOrderExtractor;

architecture BHVReplaceOrderExtractor of ReplaceOrderExtractor is

    -- Replace Order: 35 bytes. Max offset 7 -> 7+35=42 bytes -> 6 words = 384 bits.
    signal RepOrderContainer : std_logic_vector(383 downto 0) := (others => '0');
    signal cyclenum          : std_logic_vector(2 downto 0)   := "111";
    signal cyclecounter      : std_logic_vector(2 downto 0)   := (others => '0');
    signal offset_saver      : std_logic_vector(2 downto 0)   := (others => '0');
    signal tlast_r           : std_logic                       := '0';

    -- Combinational view of container after shifting in current tdata.
    -- Read on final cycle so back-to-back messages cannot corrupt output.
    signal shifted : std_logic_vector(383 downto 0);

    -- Container fills bottom-up. After 6 shifts word 0 sits at (383:320).
    -- base = 383 - offset_saver*8
    --
    -- ITCH Replace Order fields (from message byte 0):
    --   bytes 11-18: old_order_ref
    --   bytes 19-26: new_order_ref
    --   bytes 27-30: shares
    --   bytes 31-34: price
    --
    -- cyclenum: offsets 0-5 -> "101", offsets 6-7 -> "110"

begin

    s_axis_tready <= downstream_ready;
    shifted       <= RepOrderContainer(319 downto 0) & s_axis_tdata;

    process(clk)
    begin
        if rising_edge(clk) then

            tlast_r             <= s_axis_tlast;
            replace_order_valid <= '0';

            if reset = '1' then
                cyclecounter      <= (others => '0');
                cyclenum          <= "111";
                RepOrderContainer <= (others => '0');

            elsif (s_axis_tvalid = '1' or tlast_r = '1') and downstream_ready = '1' and cyclecounter = cyclenum then
                    -- Decode immediately from the fully-shifted container. Runs
                    -- even if tlast_r='1' so a message completing on the same
                    -- cycle the packet ends isn't dropped by the tlast reset below.
                    RepOrderContainer   <= shifted;
                    replace_order_valid <= '1';

                    case offset_saver is
                        -- old_ref  = base-88  downto base-151
                        -- new_ref  = base-152 downto base-215
                        -- shares   = base-216 downto base-247
                        -- price    = base-248 downto base-279
                        when "000" => -- base=383
                            old_order_ref <= shifted(295 downto 232);
                            new_order_ref <= shifted(231 downto 168);
                            shares        <= shifted(167 downto 136);
                            price         <= shifted(135 downto 104);
                        when "001" => -- base=375
                            old_order_ref <= shifted(287 downto 224);
                            new_order_ref <= shifted(223 downto 160);
                            shares        <= shifted(159 downto 128);
                            price         <= shifted(127 downto  96);
                        when "010" => -- base=367
                            old_order_ref <= shifted(279 downto 216);
                            new_order_ref <= shifted(215 downto 152);
                            shares        <= shifted(151 downto 120);
                            price         <= shifted(119 downto  88);
                        when "011" => -- base=359
                            old_order_ref <= shifted(271 downto 208);
                            new_order_ref <= shifted(207 downto 144);
                            shares        <= shifted(143 downto 112);
                            price         <= shifted(111 downto  80);
                        when "100" => -- base=351
                            old_order_ref <= shifted(263 downto 200);
                            new_order_ref <= shifted(199 downto 136);
                            shares        <= shifted(135 downto 104);
                            price         <= shifted(103 downto  72);
                        when "101" => -- base=343
                            old_order_ref <= shifted(255 downto 192);
                            new_order_ref <= shifted(191 downto 128);
                            shares        <= shifted(127 downto  96);
                            price         <= shifted( 95 downto  64);
                        when "110" => -- base=335
                            old_order_ref <= shifted(247 downto 184);
                            new_order_ref <= shifted(183 downto 120);
                            shares        <= shifted(119 downto  88);
                            price         <= shifted( 87 downto  56);
                        when "111" => -- base=327
                            old_order_ref <= shifted(239 downto 176);
                            new_order_ref <= shifted(175 downto 112);
                            shares        <= shifted(111 downto  80);
                            price         <= shifted( 79 downto  48);
                        when others => null;
                    end case;

                    cyclecounter <= "000";

                    if tlast_r = '1' then
                        cyclenum          <= "111";
                        RepOrderContainer <= (others => '0');
                    elsif replace_order_en = '1' then
                        offset_saver <= msg_start_offset;
                        cyclecounter <= "001";
                        case msg_start_offset is
                            when "000"|"001"|"010"|"011"|"100"|"101" => cyclenum <= "101";
                            when others                               => cyclenum <= "110";
                        end case;
                    end if;

            elsif tlast_r = '1' then
                cyclecounter      <= (others => '0');
                cyclenum          <= "111";
                RepOrderContainer <= (others => '0');

            elsif s_axis_tvalid = '1' and downstream_ready = '1' then

                if replace_order_en = '1' and cyclecounter = "000" then
                    offset_saver <= msg_start_offset;
                    cyclecounter <= "001";
                    case msg_start_offset is
                        when "000"|"001"|"010"|"011"|"100"|"101" => cyclenum <= "101";
                        when others                               => cyclenum <= "110";
                    end case;
                    RepOrderContainer(383 downto 64) <= RepOrderContainer(319 downto 0);
                    RepOrderContainer(63  downto  0) <= s_axis_tdata;

                elsif cyclecounter /= "000" and cyclecounter /= cyclenum then
                    cyclecounter <= std_logic_vector(unsigned(cyclecounter) + 1);
                    RepOrderContainer(383 downto 64) <= RepOrderContainer(319 downto 0);
                    RepOrderContainer(63  downto  0) <= s_axis_tdata;

                end if;
            end if;
        end if;
    end process;

end BHVReplaceOrderExtractor;
