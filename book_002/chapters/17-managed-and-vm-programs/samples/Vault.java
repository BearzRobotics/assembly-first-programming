/* Vault.java: the independent challenge. java Vault CODE prints "open" or "closed". The reader gets only the class file. */
public class Vault {
    private static final int[] DATA = {0x49, 0x4d, 0x45, 0x45, 0x4c, 0x4e};
    private static final int KEY = 0x2f;

    private static boolean check(String s) {
        if (s.length() != DATA.length) return false;
        for (int i = 0; i < DATA.length; i++) {
            if ((s.charAt(i) ^ KEY ^ (i * 3)) != DATA[i]) return false;
        }
        return true;
    }

    public static void main(String[] args) {
        System.out.println(args.length == 1 && check(args[0]) ? "open" : "closed");
    }
}
