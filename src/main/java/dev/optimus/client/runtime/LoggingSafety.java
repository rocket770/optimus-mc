package dev.optimus.client.runtime;

import org.apache.logging.log4j.LogManager;
import org.apache.logging.log4j.core.LoggerContext;

/** Rejects headless startup if an old application-classpath logging library wins resolution. */
public final class LoggingSafety {
    private LoggingSafety() {}

    public static void verify() {
        String expected = System.getProperty("optimus.log4j.version", "");
        if (!supported(expected))
            throw new IllegalStateException("Headless logging requires the updated launcher and Log4j 2.25.5 or newer.");
        verify(LogManager.class, expected);
        verify(LoggerContext.class, expected);
        LogManager.getLogger("Optimus").info("Verified headless Log4j {} API/core runtime", expected);
    }

    private static void verify(Class<?> type, String expected) {
        String actual = type.getPackage().getImplementationVersion();
        if (type.getClassLoader() != null || !expected.equals(actual))
            throw new IllegalStateException("Headless logging mismatch: " + type.getName()
                    + " loaded " + actual + "; expected bootstrap Log4j " + expected);
    }

    private static boolean supported(String version) {
        if (!version.matches("2\\.[0-9]+\\.[0-9]+")) return false;
        String[] parts = version.split("\\.");
        try {
            int minor = Integer.parseInt(parts[1]);
            int patch = Integer.parseInt(parts[2]);
            return minor > 25 || minor == 25 && patch >= 5;
        } catch (NumberFormatException invalid) {
            return false;
        }
    }
}