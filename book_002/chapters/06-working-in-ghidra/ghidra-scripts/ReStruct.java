// ReStruct.java NAME SIZE "off:type:name:length ..." - define a structure in the program's data type manager.
//   types: uint int ushort short uchar char byte;  length is the array length (1 for a plain field).
//   example: ReStruct.java account_t 24 "0:uint:id:1 4:int:balance:1 8:ushort:flags:1 10:char:name:12"
import ghidra.app.script.GhidraScript;
import ghidra.program.model.data.*;

public class ReStruct extends GhidraScript {
    static DataType type(String t) {
        switch (t) {
            case "uint": return UnsignedIntegerDataType.dataType;
            case "int": return IntegerDataType.dataType;
            case "ushort": return UnsignedShortDataType.dataType;
            case "short": return ShortDataType.dataType;
            case "uchar": return UnsignedCharDataType.dataType;
            case "char": return CharDataType.dataType;
            case "byte": return ByteDataType.dataType;
        }
        throw new IllegalArgumentException("unknown type " + t);
    }

    @Override
    public void run() throws Exception {
        String[] a = getScriptArgs();
        StructureDataType s = new StructureDataType(a[0], Integer.parseInt(a[1]));
        for (String f : a[2].trim().split("\\s+")) {
            String[] p = f.split(":");
            DataType dt = type(p[1]);
            int n = Integer.parseInt(p[3]);
            if (n > 1) dt = new ArrayDataType(dt, n, dt.getLength());
            s.replaceAtOffset(Integer.parseInt(p[0]), dt, dt.getLength(), p[2], null);
        }
        DataType added = currentProgram.getDataTypeManager().addDataType(s, DataTypeConflictHandler.REPLACE_HANDLER);
        println("defined " + added.getPathName() + " size " + added.getLength());
        for (DataTypeComponent c : ((Structure) added).getDefinedComponents())
            println(String.format("  offset %2d size %2d %s %s", c.getOffset(), c.getLength(), c.getDataType().getName(), c.getFieldName()));
    }
}
