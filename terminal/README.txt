Optimus terminal (Windows)

Keep Optimus-Terminal.cmd, Optimus-Terminal.ps1 and the lib folder together, then open the CMD file.
Minecraft must be running with the mod installed. Local control needs no chat pairing.

bots                    List running clients
use all / use BotName    Select recipients
target add Name         Add an opponent
weapon sword / fist     Choose the weapon
start / stop / status   Control the run
lobby duels / main      Join a Hypixel game or main lobby
lobbyswap 1             Switch lobby number (/swaplobby 1 also works)
logs all                Show live chat and debug output (default)
logs chat / debug / off Filter output or hide it
watch all               Follow output with -Command or redirected input
@BotName stop           Address one client
help / exit             Show commands or close the terminal

Plain commands, !o and /o syntax work. F9 in Minecraft remains the emergency stop.
Closing the terminal does not stop a bot. Use stop first when that is what you want.
Lobby commands stop the bot and cancel recovery. Use start after arriving.
These are local terminal commands; in-game !o chat cannot forward server commands.

Output follows use BotName or use all, with a bot/category label on every line.
Commands remain editable while output arrives; arrows and command history work.
Opening a log shows up to 30 recent lines. A burst shows the newest 128 lines and
reports skipped lines; the complete log remains in the client's logs/latest.log.
Chat is incoming game chat. Debug includes bot navigation/recovery events and the
client log's other messages, warnings, errors and stack traces. Formatting and
terminal control sequences are stripped. Log truncation and rotation are handled.
Closing the terminal releases log handles and leaves Minecraft running.

From PowerShell: .\Optimus-Terminal.ps1 -Bot rocke1 -Command 'logs all' prints recent
output once; -Command 'watch all' follows it until Ctrl+C. Piped/redirected input
uses the basic prompt; use watch in that case to follow output continuously.