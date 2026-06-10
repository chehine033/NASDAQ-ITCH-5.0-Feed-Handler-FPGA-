library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
entity message_framer is
port(
    clk                  : in  std_logic;
    reset                : in  std_logic;

    -------------------------------------------------------
    -- Raw stream 
    -------------------------------------------------------
    s_axis_tdata         : in  std_logic_vector(63 downto 0);
    s_axis_tvalid        : in  std_logic;
    s_axis_tlast         : in  std_logic;
    s_axis_tready        : out std_logic;
    downstream_ready     : in  std_logic;
    -------------------------------------------------------
    -- Control from parser
    -------------------------------------------------------
    parsing_done         : in  std_logic;
    stream_drop          : in  std_logic;
    meta_mold_msg_count  : in  std_logic_vector(15 downto 0);

    -------------------------------------------------------
    -- Outputs to Order Handlers
    -------------------------------------------------------
    msg_valid            : out std_logic;
    msg_start_offset     : out std_logic_vector(2 downto 0);
    msg_length           : out std_logic_vector(15 downto 0);
    msg_count_reg_port   : out std_logic_vector(15 downto 0);
    framer_active        : out std_logic
);
end message_framer;

architecture BHVmessageframer of message_framer is

signal msglengthcontainer     : std_logic_vector(15 downto 0) := (others => '0');
signal message_length_counter : std_logic_vector(15 downto 0) := (others => '0');
signal length_start_offset    : std_logic_vector(2  downto 0) := (others => '0');
signal scenario6              : std_logic := '0';
signal scenario7              : std_logic := '0';
signal activ                  : std_logic := '0';
signal lengthcapsulescenario7 : std_logic_vector(7  downto 0) := (others => '0');
signal msg_count_reg          : std_logic_vector(15 downto 0) := (others => '0');

begin
process (clk)
begin
    if rising_edge(clk) then
        if reset = '1' or s_axis_tlast = '1' then
            msglengthcontainer     <= (others => '0');
            message_length_counter <= (others => '0');
            length_start_offset    <= (others => '0');
            msg_count_reg          <= (others => '0');
            activ                  <= '0';
            msg_valid              <= '0';
            scenario6              <= '0';
            scenario7              <= '0';
            lengthcapsulescenario7 <= (others => '0');
	    

        elsif s_axis_tvalid = '1' and downstream_ready = '1' and stream_drop = '0' then

            msg_valid <= '0';

            if parsing_done = '1' then
                msglengthcontainer     <= s_axis_tdata(63 downto 48);
                msg_start_offset       <= "010";
                msg_valid              <= '1';
                msg_count_reg          <= meta_mold_msg_count;
                activ                  <= '1';
                message_length_counter <= std_logic_vector(to_unsigned(6, 16));
		length_start_offset <= std_logic_vector(resize((unsigned(s_axis_tdata(63 downto 48)) + 2) mod 8, 3));

            elsif activ = '1' then

                if unsigned(message_length_counter) + 8 > unsigned(msglengthcontainer) then
                    message_length_counter <= (others => '0');

                    case length_start_offset is
                        when "000" =>
                            length_start_offset    <= std_logic_vector(resize((unsigned(s_axis_tdata(63 downto 48)) + 2) mod 8, 3));
                            msglengthcontainer     <= s_axis_tdata(63 downto 48);
                            msg_valid              <= '1';
                            msg_start_offset       <= "010";
                            if unsigned(msg_count_reg) > 0 then
                                msg_count_reg <= std_logic_vector(unsigned(msg_count_reg) - 1);
                            end if;
                            message_length_counter <= std_logic_vector(to_unsigned(6, 16));

                        when "001" =>
                            length_start_offset    <= std_logic_vector(resize((unsigned(s_axis_tdata(55 downto 40)) + 3) mod 8, 3));
                            msglengthcontainer     <= s_axis_tdata(55 downto 40);
                            msg_valid              <= '1';
                            msg_start_offset       <= "011";
                            if unsigned(msg_count_reg) > 0 then
                                msg_count_reg <= std_logic_vector(unsigned(msg_count_reg) - 1);
                            end if;
                            message_length_counter <= std_logic_vector(to_unsigned(5, 16));

                        when "010" =>
                            length_start_offset    <= std_logic_vector(resize((unsigned(s_axis_tdata(47 downto 32)) + 4) mod 8, 3));
                            msglengthcontainer     <= s_axis_tdata(47 downto 32);
                            msg_valid              <= '1';
                            msg_start_offset       <= "100";
                            if unsigned(msg_count_reg) > 0 then
                                msg_count_reg <= std_logic_vector(unsigned(msg_count_reg) - 1);
                            end if;
                            message_length_counter <= std_logic_vector(to_unsigned(4, 16));

                        when "011" =>
                            length_start_offset    <= std_logic_vector(resize((unsigned(s_axis_tdata(39 downto 24)) + 5) mod 8, 3));
                            msglengthcontainer     <= s_axis_tdata(39 downto 24);
                            msg_valid              <= '1';
                            msg_start_offset       <= "101";
                            if unsigned(msg_count_reg) > 0 then
                                msg_count_reg <= std_logic_vector(unsigned(msg_count_reg) - 1);
                            end if;
                            message_length_counter <= std_logic_vector(to_unsigned(3, 16));

                        when "100" =>
                            length_start_offset    <= std_logic_vector(resize((unsigned(s_axis_tdata(31 downto 16)) + 6) mod 8, 3));
                            msglengthcontainer     <= s_axis_tdata(31 downto 16);
                            msg_valid              <= '1';
                            msg_start_offset       <= "110";
                            if unsigned(msg_count_reg) > 0 then
                                msg_count_reg <= std_logic_vector(unsigned(msg_count_reg) - 1);
                            end if;
                            message_length_counter <= std_logic_vector(to_unsigned(2, 16));

                        when "101" =>
                            length_start_offset    <= std_logic_vector(resize((unsigned(s_axis_tdata(23 downto 8)) + 7) mod 8, 3));
                            msglengthcontainer     <= s_axis_tdata(23 downto 8);
                            msg_valid              <= '1';
                            msg_start_offset       <= "111";
                            if unsigned(msg_count_reg) > 0 then
                                msg_count_reg <= std_logic_vector(unsigned(msg_count_reg) - 1);
                            end if;
                            message_length_counter <= std_logic_vector(to_unsigned(1, 16));

                        when "110" =>
                            length_start_offset <= std_logic_vector(resize(unsigned(s_axis_tdata(15 downto 0)) mod 8, 3));
                            msglengthcontainer  <= s_axis_tdata(15 downto 0);
                            scenario6           <= '1';
                            if unsigned(msg_count_reg) > 0 then
                                msg_count_reg <= std_logic_vector(unsigned(msg_count_reg) - 1);
                            end if;

                        when "111" =>
                            scenario7              <= '1';
                            lengthcapsulescenario7 <= s_axis_tdata(7 downto 0);
                            if unsigned(msg_count_reg) > 0 then
                                msg_count_reg <= std_logic_vector(unsigned(msg_count_reg) - 1);
                            end if;

                        when others => null;
                    end case;

                elsif scenario7 = '1' then
                    length_start_offset             <= std_logic_vector(resize((unsigned(lengthcapsulescenario7 & s_axis_tdata(63 downto 56)) + 1) mod 8, 3));
                    scenario7                       <= '0';
                    msglengthcontainer(15 downto 8) <= lengthcapsulescenario7;
                    msglengthcontainer(7  downto 0) <= s_axis_tdata(63 downto 56);
                    msg_valid                       <= '1';
                    msg_start_offset                <= "001";
                    message_length_counter          <= std_logic_vector(to_unsigned(7, 16));

                elsif scenario6 = '1' then
                    scenario6              <= '0';
                    msg_valid              <= '1';
                    msg_start_offset       <= "000";
                    message_length_counter <= std_logic_vector(to_unsigned(8, 16));

                else
                    message_length_counter <= std_logic_vector(unsigned(message_length_counter) + 8);
                end if;
            end if;
        end if;
    end if;
end process;

msg_count_reg_port <= msg_count_reg;
s_axis_tready      <= downstream_ready;
framer_active      <= activ;
msg_length         <= msglengthcontainer;

end BHVmessageframer;