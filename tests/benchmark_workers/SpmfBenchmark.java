package ca.pfv.spmf.algorithms.frequentpatterns.negFIN;

import java.io.BufferedReader;
import java.io.InputStreamReader;
import java.lang.management.CompilationMXBean;
import java.lang.management.GarbageCollectorMXBean;
import java.lang.management.ManagementFactory;
import java.util.List;
import java.util.Locale;

public final class SpmfBenchmark {
    private static long gcTime(List<GarbageCollectorMXBean> collectors) {
        long milliseconds = 0;
        for (GarbageCollectorMXBean collector : collectors) {
            milliseconds += Math.max(0, collector.getCollectionTime());
        }
        return milliseconds;
    }

    public static void main(String[] args) throws Exception {
        String input = args[0];
        String output = args[1];
        double minsup = Double.parseDouble(args[2]);
        CompilationMXBean compilation = ManagementFactory.getCompilationMXBean();
        if (compilation == null || !compilation.isCompilationTimeMonitoringSupported()) {
            throw new IllegalStateException("JVM compilation-time counter is unavailable");
        }
        List<GarbageCollectorMXBean> collectors = ManagementFactory.getGarbageCollectorMXBeans();
        BufferedReader commands = new BufferedReader(new InputStreamReader(System.in));
        for (String command; (command = commands.readLine()) != null;) {
            if (!command.equals("RUN")) {
                throw new IllegalArgumentException(command);
            }

            long beforeGC = gcTime(collectors);
            long beforeCompile = compilation.getTotalCompilationTime();
            long start = System.nanoTime();
            AlgoNegFIN miner = new AlgoNegFIN();
            miner.runAlgorithm(input, minsup, output);
            long elapsed = System.nanoTime() - start;
            long compile = compilation.getTotalCompilationTime() - beforeCompile;
            long gc = gcTime(collectors) - beforeGC;

            System.out.printf(Locale.ROOT, "RESULT,%.9f,%.3f,%.3f,%d,%d%n",
                    elapsed / 1e9, compile / 1e3, gc / 1e3, miner.outputCount, miner.minSupport);
            System.out.flush();
        }
    }
}
