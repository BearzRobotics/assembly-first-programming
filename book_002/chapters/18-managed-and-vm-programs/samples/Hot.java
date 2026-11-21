/* Hot.java: one method called often enough for the JIT compiler to take an interest, and one called once. */
public class Hot {
    static int step(int x) { return (x * 31 + 7) ^ (x >>> 3); }

    public static void main(String[] args) {
        int x = 1;
        for (int i = 0; i < 10_000_000; i++) x = step(x);
        System.out.println(x);
    }
}
