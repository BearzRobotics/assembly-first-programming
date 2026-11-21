/* Tally.java: sums the numbers on its command line, with a rule: negative numbers count double, and the total is capped. */
public class Tally {
    static final int CAP = 1000;
    static int total;

    static int weight(int n) {
        return n < 0 ? 2 * -n : n;
    }

    static String label(int t) {
        switch (t / 100) {
            case 0:  return "small";
            case 1:  return "medium";
            default: return "large";
        }
    }

    public static void main(String[] args) {
        for (String a : args) {
            total += weight(Integer.parseInt(a));
            if (total > CAP) { total = CAP; break; }
        }
        System.out.println(total + " " + label(total));
    }
}
