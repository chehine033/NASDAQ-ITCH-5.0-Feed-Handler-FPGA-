library IEEE;
use IEEE.STD_LOGIC_1164.all;

entity UDPMoldHeader is 
port( 	
	clk: in std_logic;
	reset: in std_logic;
	ready : in  std_logic ; --taken from the downstream output (if we have a problem downstream)
	tvalid:in std_logic;--same one in the UDPparser input
        streamin64bit : in std_logic_vector(63 downto 0);
	done :out std_logic;--signals remaining components that the parsing of the mold is done which lets them know that the next incoming byte is downstream packet payload
	sessionID: out std_logic_vector(79 downto 0);
	sequencenum: out std_logic_vector (63 downto 0);
	MessageCount: out std_logic_vector (15 downto 0);
	remainingbytes: out std_logic_vector(31 downto 0)--will be included as output for the next-inline component
);
end UDPMoldHeader;

architecture BHVUDPMoldHeader of UDPMoldHeader is
signal TBContainer : std_logic_vector(191 downto 0) := (others => '0');
signal validbytescounter: std_logic_vector(2 downto 0) := (others => '0');

begin
	process(clk)
	begin
		if rising_edge(clk) then
			if reset='0' then 
				TBContainer<=(others=>'0');
				validbytescounter <= "000";
			

			else 
				if ready='1' and tvalid='1' then

					if validbytescounter(2)='0'  then
					  
						TBContainer(63  downto 0)<=streamin64bit;
						TBContainer(127 downto 64)<=TBContainer(63 downto 0);
						TBContainer(191 downto 128)<=TBContainer(127 downto 64);
						validbytescounter <= validbytescounter(1 downto 0) & '1';
					
					else 
						validbytescounter <= "000";
					end if ;
				end if;
			
			end if;
		end if;
	end process;
done <= validbytescounter(2);
sessionID      <= TBContainer(191 downto 112); -- 80 bits
sequencenum    <= TBContainer(111 downto 48);  -- 64 bits  
MessageCount   <= TBContainer(47 downto 32); -- 16 bits
remainingbytes <= TBContainer(31 downto 0);    
end;	

