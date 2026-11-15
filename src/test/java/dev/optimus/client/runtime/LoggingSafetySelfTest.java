package dev.optimus.client.runtime;

/** The normal Gradle classpath contains legacy Log4j and must never satisfy the runtime guard. */
public final class LoggingSafetySelfTest {
    public static void main(String[] args) {
        String previous = System.getProperty("optimus.log4j.version");
        int checks = 0;
        try {
            for (String version : new String[] {"", "2.0-beta9", "2.25.4", "3.0.0", "2.25.5"}) {
                System.setProperty("optimus.log4j.version", version);
                try {
                    LoggingSafety.verify();
                    throw new AssertionError("Legacy classpath accepted for " + version);
                } catch (IllegalStateException expected) {
                    checks++;
                }
            }
        } finally {
            if (previous == null) System.clearProperty("optimus.log4j.version");
            else System.setProperty("optimus.log4j.version", previous);
        }
        System.out.println("PASS: " + checks + " headless logging downgrade/mismatch checks");
    }
}