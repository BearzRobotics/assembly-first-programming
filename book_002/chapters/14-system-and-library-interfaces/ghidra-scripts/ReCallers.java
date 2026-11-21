// ReCallers.java <function> <table-file> - for every call to FUNCTION, print the caller and the constant it passes just before the call:
// a PUSH of an immediate (a seventh argument goes on the stack) or a MOV of an immediate into EDI (the first argument).
// glibc's __syscall_cancel takes the system call NUMBER as its LAST argument, so this resolves the calls that ReSyscalls.java
// reports as "not a constant here": the number is chosen by the caller, not by the wrapper.
import ghidra.app.script.GhidraScript;
import ghidra.program.model.listing.*;
import ghidra.program.model.lang.Register;
import ghidra.program.model.scalar.Scalar;
import ghidra.program.model.symbol.*;
import java.io.*;
import java.util.*;

public class ReCallers extends GhidraScript {
    @Override
    public void run() throws Exception {
        String[] a = getScriptArgs();
        Map<Long, String> names = new HashMap<>();
        try (BufferedReader r = new BufferedReader(new FileReader(a[1]))) {
            String line;
            while ((line = r.readLine()) != null) {
                String[] p = line.trim().split(" ");
                if (p.length == 2) names.put(Long.parseLong(p[0]), p[1]);
            }
        }
        Function target = null;
        for (Function f : currentProgram.getFunctionManager().getFunctions(true)) {
            if (f.getName().equals(a[0])) { target = f; break; }
        }
        if (target == null) { println("no such function: " + a[0]); return; }
        TreeMap<String, String> rows = new TreeMap<>();
        for (Reference ref : getReferencesTo(target.getEntryPoint())) {
            if (!ref.getReferenceType().isCall()) continue;
            Instruction call = getInstructionAt(ref.getFromAddress());
            Long num = null;
            // pass 1: a PUSH of an immediate (the seventh argument: glibc's __syscall_cancel takes the number there)
            Instruction p = call == null ? null : call.getPrevious();
            for (int back = 0; p != null && back < 10 && num == null; back++, p = p.getPrevious()) {
                if (p.getMnemonicString().equals("PUSH") && p.getNumOperands() == 1 && p.getScalar(0) != null)
                    num = p.getScalar(0).getUnsignedValue();
            }
            // pass 2: otherwise a MOV of an immediate into EDI (the first argument)
            p = call == null ? null : call.getPrevious();
            for (int back = 0; p != null && back < 10 && num == null; back++, p = p.getPrevious()) {
                if (!p.getMnemonicString().equals("MOV") || p.getNumOperands() != 2) continue;
                Register dst = p.getRegister(0);
                if (dst == null || !(dst.getName().equals("EDI") || dst.getName().equals("RDI"))) continue;
                Scalar sc = p.getScalar(1);
                if (sc != null) num = sc.getUnsignedValue();
                break;
            }
            Function f = getFunctionContaining(ref.getFromAddress());
            rows.put(ref.getFromAddress().toString(), String.format("%-26s %5s %s", f == null ? "?" : f.getName(),
                    num == null ? "?" : num.toString(), num == null ? "" : names.getOrDefault(num, "?")));
        }
        for (Map.Entry<String, String> e : rows.entrySet()) println(e.getKey() + " " + e.getValue());
        println("callers: " + rows.size());
    }
}
