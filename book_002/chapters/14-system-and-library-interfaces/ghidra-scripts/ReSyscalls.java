// ReSyscalls.java <syscall-table-file> - find every SYSCALL instruction and the number the program loads into rax before it.
// For each site print: address, containing function, the number (or "?" when it is not a constant right there) and the call's name.
// The table file has lines "NUMBER NAME" (book_002/chapters/14-system-and-library-interfaces/syscall-table.sh makes it).
import ghidra.app.script.GhidraScript;
import ghidra.program.model.listing.*;
import ghidra.program.model.lang.Register;
import ghidra.program.model.scalar.Scalar;
import java.io.*;
import java.util.*;

public class ReSyscalls extends GhidraScript {
    @Override
    public void run() throws Exception {
        String[] a = getScriptArgs();
        Map<Long, String> names = new HashMap<>();
        try (BufferedReader r = new BufferedReader(new FileReader(a[0]))) {
            String line;
            while ((line = r.readLine()) != null) {
                String[] p = line.trim().split(" ");
                if (p.length == 2) names.put(Long.parseLong(p[0]), p[1]);
            }
        }
        int known = 0, unknown = 0;
        InstructionIterator it = currentProgram.getListing().getInstructions(true);
        while (it.hasNext()) {
            Instruction ins = it.next();
            if (!ins.getMnemonicString().equals("SYSCALL")) continue;
            Long num = null;
            Instruction p = ins.getPrevious();
            for (int back = 0; p != null && back < 12 && num == null; back++, p = p.getPrevious()) {
                if (!p.getMnemonicString().equals("MOV") || p.getNumOperands() != 2) continue;
                Register dst = p.getRegister(0);
                if (dst == null || !(dst.getName().equals("EAX") || dst.getName().equals("RAX"))) continue;
                Scalar s = p.getScalar(1);
                if (s != null) num = s.getUnsignedValue();
                break;
            }
            Function f = getFunctionContaining(ins.getAddress());
            String fn = f == null ? "?" : f.getName();
            if (num != null) known++; else unknown++;
            println(String.format("%s %-14s %5s %s", ins.getAddress(), fn, num == null ? "?" : num.toString(),
                    num == null ? "(not a constant here)" : names.getOrDefault(num, "?")));
        }
        println("sites: " + (known + unknown) + ", resolved: " + known + ", unresolved: " + unknown);
    }
}
