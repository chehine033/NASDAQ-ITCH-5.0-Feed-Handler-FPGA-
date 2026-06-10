library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity DeleteOrderExtractor is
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
    delete_order_en      : in  std_logic;
    delete_order_valid   : out std_logic;
    order_ref            : out std_logic_vector(63 downto 0);
    locate               : out std_logic_vector(15 downto 0)
);
end DeleteOrderExtractor;

architecture BHVDeleteOrderExtractor of DeleteOrderExtractor is

    -- Delete Order: 19 bytes. Max offset 7 -> 7+19=26 bytes -> 4 words = 256 bits.
    signal DelOrderContainer : std_logic_vector(255 downto 0) := (others => '0');
    signal cyclenum          : std_logic_vector(2 downto 0)   := "111";
    signal cyclecounter      : std_logic_vector(2 downto 0)   := (others => '0');
    signal offset_saver      : std_logic_vector(2 downto 0)   := (others => '0');
    signal tlast_r           : std_logic                       := '0';

    -- Combinational view of container after shifting in current tdata.
    -- Read on final cycle so back-to-back messages cannot corrupt output.
    signal shifted : std_logic_vector(255 downto 0);

    -- Container fills bottom-up. After 4 shifts word 0 sits at (255:192).
    -- base = 255 - offset_saver*8
    --
    -- ITCH Delete Order fields (from message byte 0):
    --   bytes 1-2  : locate
    --   bytes 11-18: order_ref
    --
    -- cyclenum: offsets 0-5 -> "011", offsets 6-7 -> "100"

begin

    s_axis_tready <= downstream_ready;
    shifted       <= DelOrderContainer(191 downto 0) & s_axis_tdata;

    process(clk)
    begin
        if rising_edge(clk) then

            tlast_r            <= s_axis_tlast;
            delete_order_valid <= '0';

            if reset = '1' then
                cyclecounter      <= (others => '0');
                cyclenum          <= "111";
                DelOrderContainer <= (others => '0');

            elsif (s_axis_tvalid = '1' or tlast_r = '1') and downstream_ready = '1' and cyclecounter = cyclenum then
                    -- Decode immediately from the fully-shifted container. Runs
                    -- even if tlast_r='1' so a message completing on the same
                    -- cycle the packet ends isn't dropped by the tlast reset below.
                    DelOrderContainer  <= shifted;
                    delete_order_valid <= '1';

                    case offset_saver is
                        when "000" => -- base=255
                            locate    <= shifted(247 downto 232);
                            order_ref <= shifted(167 downto 104);
                        when "001" => -- base=247
                            locate    <= shifted(239 downto 224);
                            order_ref <= shifted(159 downto  96);
                        when "010" => -- base=239
                            locate    <= shifted(231 downto 216);
                            order_ref <= shifted(151 downto  88);
                        when "011" => -- base=231
                            locate    <= shifted(223 downto 208);
                            order_ref <= shifted(143 downto  80);
                        when "100" => -- base=223
                            locate    <= shifted(215 downto 200);
                            order_ref <= shifted(135 downto  72);
                        when "101" => -- base=215
                            locate    <= shifted(207 downto 192);
                            order_ref <= shifted(127 downto  64);
                        when "110" => -- base=207
                            locate    <= shifted(199 downto 184);
                            order_ref <= shifted(119 downto  56);
                        when "111" => -- base=199
                            locate    <= shifted(191 downto 176);
                            order_ref <= shifted(111 downto  48);
                        when others => null;
                    end case;

                    cyclecounter <= "000";

                    if tlast_r = '1' then
                        cyclenum          <= "111";
                        DelOrderContainer <= (others => '0');
                    elsif delete_order_en = '1' then
                        offset_saver <= msg_start_offset;
                        cyclecounter <= "001";
                        case msg_start_offset is
                            when "000"|"001"|"010"|"011"|"100"|"101" => cyclenum <= "011";
                            when others                               => cyclenum <= "100";
                        end case;
                    end if;

            elsif tlast_r = '1' then
                cyclecounter      <= (others => '0');
                cyclenum          <= "111";
                DelOrderContainer <= (others => '0');

            elsif s_axis_tvalid = '1' and downstream_ready = '1' then

                if delete_order_en = '1' and cyclecounter = "000" then
                    offset_saver <= msg_start_offset;
                    cyclecounter <= "001";
                    case msg_start_offset is
                        when "000"|"001"|"010"|"011"|"100"|"101" => cyclenum <= "011";
                        when others                               => cyclenum <= "100";
                    end case;
                    DelOrderContainer(255 downto 64) <= DelOrderContainer(191 downto 0);
                    DelOrderContainer(63  downto  0) <= s_axis_tdata;

                elsif cyclecounter /= "000" and cyclecounter /= cyclenum then
                    cyclecounter <= std_logic_vector(unsigned(cyclecounter) + 1);
                    DelOrderContainer(255 downto 64) <= DelOrderContainer(191 downto 0);
                    DelOrderContainer(63  downto  0) <= s_axis_tdata;

                end if;
            end if;
        end if;
    end process;

end BHVDeleteOrderExtractor;
