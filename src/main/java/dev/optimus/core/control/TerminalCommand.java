package dev.optimus.core.control;

import java.util.Locale;

/** Local terminal permissions, separate from UUID-bound in-game chat control. */
public final class TerminalCommand {
    private TerminalCommand() {}

    public static String[] parse(String body, String botName) {
        String[] args = RemoteCommand.parseArguments(body, botName);
        if (args == null) return null;
        if (serverCommand(args) != null) return args;
        return RemoteCommand.authorize(args, false);
    }

    /** Only explicit lobby navigation is forwarded; arbitrary server commands stay unsupported. */
    public static String serverCommand(String[] args) {
        if (args.length == 0) return null;
        String action = args[0].toLowerCase(Locale.ROOT);
        if (action.startsWith("/")) action = action.substring(1);
        if ("lobby".equals(action)) {
            if (args.length == 1) return "/lobby";
            if (args.length == 2 && args[1].matches("[a-zA-Z][a-zA-Z0-9_]{0,31}"))
                return "/lobby " + args[1].toLowerCase(Locale.ROOT);
            throw new IllegalArgumentException("Usage: lobby [game], for example lobby duels.");
        }
        if ("lobbyswap".equals(action) || "swaplobby".equals(action)) {
            if (args.length == 2 && args[1].matches("[0-9]+")) {
                try {
                    int number = Integer.parseInt(args[1]);
                    if (number > 0) return "/swaplobby " + number;
                } catch (NumberFormatException ignored) {
                    // Overflow is an invalid lobby number, not a transport failure.
                }
            }
            throw new IllegalArgumentException("Usage: lobbyswap <positive lobby number>.");
        }
        return null;
    }
}