package dev.optimus.client.runtime;

import org.apache.logging.log4j.LogManager;
import org.apache.logging.log4j.core.LoggerContext;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Paths;

/** Standalone integration probe, run with the provisioned Java 8 bootstrap logging libraries. */
public final class LoggingSecurityProbe {
    public static void main(String[] args) throws Exception {
        LoggingSafety.verify();
        Class<?> manager = Class.forName("org.apache.logging.log4j.core.net.JndiManager");
        if (!Boolean.FALSE.equals(manager.getMethod("isJndiLookupEnabled").invoke(null)))
            throw new AssertionError("JNDI lookups are enabled");
        System.setProperty("optimus.logging.probe", "LOOKUP_EVALUATED");
        String message = "LOGGING_PROBE ${sys:optimus.logging.probe} ${jndi:invalid:optimus-probe}";
        LogManager.getLogger("Optimus.LoggingProbe").info(message);
        ((LoggerContext) LogManager.getContext(false)).stop();
        String output = new String(Files.readAllBytes(Paths.get("logs/latest.log")), StandardCharsets.UTF_8);
        if (!output.contains(message) || output.contains("LOOKUP_EVALUATED"))
            throw new AssertionError("Logging expanded or lost the literal lookup probe");
        System.out.println("PASS: verified Log4j version, bootstrap ownership and disabled JNDI");
    }
}