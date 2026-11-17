// ReData.java ADDRESS LABEL TYPE COUNT - say what the bytes at ADDRESS are: a label, and COUNT elements of a data type from the data type manager.
import ghidra.app.script.GhidraScript;
import ghidra.program.model.address.*;
import ghidra.program.model.data.*;
import ghidra.program.model.symbol.SourceType;

public class ReData extends GhidraScript {
    @Override
    public void run() throws Exception {
        String[] a = getScriptArgs();
        Address at = toAddr(a[0]);
        DataType dt = currentProgram.getDataTypeManager().getDataType("/" + a[2]);
        if (dt == null) { println("no data type /" + a[2]); return; }
        int n = Integer.parseInt(a[3]);
        DataType t = n > 1 ? new ArrayDataType(dt, n, dt.getLength()) : dt;
        clearListing(at, at.add(t.getLength() - 1));
        createData(at, t);
        createLabel(at, a[1], true, SourceType.USER_DEFINED);
        println("defined " + a[1] + " at " + at + ": " + t.getName() + " (" + t.getLength() + " bytes)");
    }
}
