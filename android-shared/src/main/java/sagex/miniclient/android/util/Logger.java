package sagex.miniclient.android.util;

import sagex.miniclient.logging.ILogger;
import org.slf4j.LoggerFactory;
import com.google.firebase.crashlytics.FirebaseCrashlytics;

public class Logger implements ILogger
{
    private Class cls;
    private org.slf4j.Logger log;

    /**
     * Crashlytics is optional. google-services.json is gitignored and absent from a fresh
     * clone, in which case no default FirebaseApp exists and FirebaseCrashlytics.getInstance()
     * throws IllegalStateException. Since every method below is on a logging path, an
     * unguarded call meant the app died on its first log line -- i.e. precisely when
     * something else had already gone wrong.
     *
     * Resolved once and cached. That is safe because firebase-common installs
     * FirebaseInitProvider, a ContentProvider that runs before Application.onCreate, so by
     * the time any application code logs, Firebase is either initialised or never will be.
     * Throwable (not Exception) is caught so that a missing class degrades to a no-op too.
     */
    private static volatile FirebaseCrashlytics crashlytics;
    private static volatile boolean crashlyticsResolved;

    private static FirebaseCrashlytics crashlytics()
    {
        if (!crashlyticsResolved)
        {
            synchronized (Logger.class)
            {
                if (!crashlyticsResolved)
                {
                    try
                    {
                        crashlytics = FirebaseCrashlytics.getInstance();
                    }
                    catch (Throwable t)
                    {
                        crashlytics = null;
                    }
                    crashlyticsResolved = true;
                }
            }
        }

        return crashlytics;
    }

    /** True when crash reporting is available; useful for callers that want to branch. */
    public static boolean isCrashReportingAvailable()
    {
        return crashlytics() != null;
    }

    private static void crashLog(String message)
    {
        FirebaseCrashlytics c = crashlytics();
        if (c != null) c.log(message);
    }

    private static void crashRecord(Throwable t)
    {
        FirebaseCrashlytics c = crashlytics();
        if (c != null) c.recordException(t);
    }

    public static Logger getLogger(Class cls)
    {
        Logger log = new Logger();
        log.log = LoggerFactory.getLogger(cls);

        return log;
    }

    public static Logger getLogger(String name)
    {
        Logger log = new Logger();
        log.log = LoggerFactory.getLogger(name);

        return log;
    }

    @Override
    public ILogger getLoggerInstance(String name)
    {
        return Logger.getLogger(name);
    }

    @Override
    public ILogger getLoggerInstance(Class cls)
    {
        return Logger.getLogger(cls);
    }

    @Override
    public void recordException(Throwable t)
    {
        crashRecord(t);
    }

    @Override
    public void logError(String message)
    {
        crashLog(message);
        log.error(message);
    }

    @Override
    public void logError(String message, Throwable t)
    {
        crashLog(message);
        crashRecord(t);
        log.error(message);
    }

    @Override
    public void logWarning(String message)
    {
        crashLog(message);
        log.warn(message);
    }

    @Override
    public void logWarning(String message, Throwable t)
    {
        crashLog(message);
        crashRecord(t);
        log.warn(message, t);
    }

    @Override
    public void logDebug(String message)
    {
        crashLog(message);
        log.debug(message);
    }

    @Override
    public void logDebug(String message, Throwable t)
    {
        crashLog(message);
        crashRecord(t);
        log.debug(message, t);
    }

    @Override
    public void logInfo(String message)
    {
        crashLog(message);
        log.info(message);
    }

    @Override
    public void logInfo(String message, Throwable t)
    {
        crashLog(message);
        crashRecord(t);
        log.info(message, t);
    }

    @Override
    public void logTrace(String message)
    {
        crashLog(message);
        log.trace(message);
    }

    @Override
    public void logTrace(String message, Throwable t)
    {
        crashLog(message);
        crashRecord(t);
        log.trace(message, t);
    }

    @Override
    public void setCustomKey(String key, String value)
    {
        FirebaseCrashlytics c = crashlytics();
        if (c != null) c.setCustomKey(key, value);
    }

    @Override
    public void setUserID(String userID)
    {
        FirebaseCrashlytics c = crashlytics();
        if (c != null) c.setUserId(userID);
    }
}
