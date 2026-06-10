library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity AddOrderExtractor is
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
    add_order_en         : in  std_logic;
    add_order_valid      : out std_logic;
    order_ref            : out std_logic_vector(63 downto 0);
    sid                  : out std_logic;
    shares               : out std_logic_vector(31 downto 0);
    price                : out std_logic_vector(31 downto 0);
    stock                : out std_logic_vector(63 downto 0);
    locate               : out std_logic_vector(15 downto 0)
);
end AddOrderExtractor;

architecture BHVAddOrderExtractor of AddOrderExtractor is

    signal AddOrderContainer : std_logic_vector(383 downto 0) := (others => '0');
    signal cyclenum          : std_logic_vector(2 downto 0)   := "111";
    signal cyclecounter      : std_logic_vector(2 downto 0)   := (others => '0');
    signal offset_saver      : std_logic_vector(2 downto 0)   := (others => '0');
    signal tlast_r           : std_logic                       := '0';

    -- Combinational view of the container after shifting in the word
    -- currently on s_axis_tdata. Used on the final capture cycle so the
    -- output can be decoded immediately, before offset_saver/cyclenum get
    -- overwritten for a back-to-back next message.
    signal shifted : std_logic_vector(383 downto 0);

begin

    s_axis_tready <= downstream_ready;

    shifted <= AddOrderContainer(319 downto 0) & s_axis_tdata;

    process(clk)
    begin
        if rising_edge(clk) then

            tlast_r         <= s_axis_tlast;
            add_order_valid <= '0';

            if reset = '1' then
                cyclecounter      <= (others => '0');
                cyclenum          <= "111";
                AddOrderContainer <= (others => '0');

            elsif (s_axis_tvalid = '1' or tlast_r = '1') and downstream_ready = '1' and cyclecounter = cyclenum then

                    -- Decode immediately from the fully-shifted container so a
                    -- back-to-back message starting this same cycle (which
                    -- overwrites offset_saver/cyclenum below) can't corrupt
                    -- this message's output. Runs even if tlast_r='1' so a
                    -- message completing on the same cycle the packet ends
                    -- isn't dropped by the tlast reset below.
                    AddOrderContainer <= shifted;

                    add_order_valid <= '1';
                    case offset_saver is
                        when "000" => -- base=383
                            locate    <= shifted(375 downto 360);
                            order_ref <= shifted(295 downto 232);
                            if shifted(224) = '1' then sid <= '1'; else sid <= '0'; end if;
                            shares    <= shifted(223 downto 192);
                            stock     <= shifted(191 downto 128);
                            price     <= shifted(127 downto  96);
                        when "001" => -- base=375
                            locate    <= shifted(367 downto 352);
                            order_ref <= shifted(287 downto 224);
                            if shifted(216) = '1' then sid <= '1'; else sid <= '0'; end if;
                            shares    <= shifted(215 downto 184);
                            stock     <= shifted(183 downto 120);
                            price     <= shifted(119 downto  88);
                        when "010" => -- base=367
                            locate    <= shifted(359 downto 344);
                            order_ref <= shifted(279 downto 216);
                            if shifted(208) = '1' then sid <= '1'; else sid <= '0'; end if;
                            shares    <= shifted(207 downto 176);
                            stock     <= shifted(175 downto 112);
                            price     <= shifted(111 downto  80);
                        when "011" => -- base=359
                            locate    <= shifted(351 downto 336);
                            order_ref <= shifted(271 downto 208);
                            if shifted(200) = '1' then sid <= '1'; else sid <= '0'; end if;
                            shares    <= shifted(199 downto 168);
                            stock     <= shifted(167 downto 104);
                            price     <= shifted(103 downto  72);
                        when "100" => -- base=351
                            locate    <= shifted(343 downto 328);
                            order_ref <= shifted(263 downto 200);
                            if shifted(192) = '1' then sid <= '1'; else sid <= '0'; end if;
                            shares    <= shifted(191 downto 160);
                            stock     <= shifted(159 downto  96);
                            price     <= shifted( 95 downto  64);
                        when "101" => -- base=343
                            locate    <= shifted(335 downto 320);
                            order_ref <= shifted(255 downto 192);
                            if shifted(184) = '1' then sid <= '1'; else sid <= '0'; end if;
                            shares    <= shifted(183 downto 152);
                            stock     <= shifted(151 downto  88);
                            price     <= shifted( 87 downto  56);
                        when "110" => -- base=335
                            locate    <= shifted(327 downto 312);
                            order_ref <= shifted(247 downto 184);
                            if shifted(176) = '1' then sid <= '1'; else sid <= '0'; end if;
                            shares    <= shifted(175 downto 144);
                            stock     <= shifted(143 downto  80);
                            price     <= shifted( 79 downto  48);
                        when "111" => -- base=327
                            locate    <= shifted(319 downto 304);
                            order_ref <= shifted(239 downto 176);
                            if shifted(168) = '1' then sid <= '1'; else sid <= '0'; end if;
                            shares    <= shifted(167 downto 136);
                            stock     <= shifted(135 downto  72);
                            price     <= shifted( 71 downto  40);
                        when others => null;
                    end case;

                    cyclecounter <= "000";

                    if tlast_r = '1' then
                        cyclenum          <= "111";
                        AddOrderContainer <= (others => '0');
                    elsif add_order_en = '1' then
                        offset_saver <= msg_start_offset;
                        cyclecounter <= "001";
                        case msg_start_offset is
                            when "000" | "001" | "010" | "011" | "100" => cyclenum <= "101";
                            when others                                  => cyclenum <= "110";
                        end case;
                    end if;

            elsif tlast_r = '1' then
                cyclecounter      <= (others => '0');
                cyclenum          <= "111";
                AddOrderContainer <= (others => '0');

            elsif s_axis_tvalid = '1' and downstream_ready = '1' then

                if add_order_en = '1' and cyclecounter = "000" then
                    offset_saver  <= msg_start_offset;
                    cyclecounter  <= "001";
                    case msg_start_offset is
                        when "000" | "001" | "010" | "011" | "100" => cyclenum <= "101";
                        when others                                  => cyclenum <= "110";
                    end case;
                    AddOrderContainer(383 downto 64) <= AddOrderContainer(319 downto 0);
                    AddOrderContainer(63  downto  0) <= s_axis_tdata;

                elsif cyclecounter /= "000" and cyclecounter /= cyclenum then
                    cyclecounter <= std_logic_vector(unsigned(cyclecounter) + 1);
                    AddOrderContainer(383 downto 64) <= AddOrderContainer(319 downto 0);
                    AddOrderContainer(63  downto  0) <= s_axis_tdata;

                end if;

            end if;
        end if;
    end process;

end BHVAddOrderExtractor;
