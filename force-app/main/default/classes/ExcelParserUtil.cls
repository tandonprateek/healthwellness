/**
 * ExcelParserUtil
 * Parses binary Excel (.xlsx / .xls) Blob data into a plain-text CSV-like
 * string that can be fed into the EinsteinPromptService for structuring.
 *
 * Strategy:
 *   .xlsx  → unzip (ZIP/OOXML format) → extract xl/sharedStrings.xml +
 *            xl/worksheets/sheet1.xml → reconstruct rows as CSV
 *   .xls   → treat as raw binary; extract printable ASCII runs as fallback
 *
 * Limitations (acceptable for prescription parsing):
 *   - Handles single-sheet workbooks (Sheet1 / first sheet)
 *   - No formula evaluation — only stored cell values are read
 *   - Merged cells are flattened
 *   - Max file size governed by Salesforce Blob / heap limits (~6 MB)
 *
 * Called by: PrescriptionParserService.parseExcel()
 *
 * @author   Health Platform Team
 * @version  1.0
 */
public with sharing class ExcelParserUtil {

    // ─────────────────────────────────────────────────────────────────────────
    // PUBLIC ENTRY POINT
    // ─────────────────────────────────────────────────────────────────────────

    /**
     * Convert an Excel Blob to a CSV-style String.
     *
     * @param excelData  Raw bytes from ContentVersion.VersionData
     * @return           Multi-line CSV string; rows separated by '\n',
     *                   columns by ','
     */
    public static String toCSV(Blob excelData) {
        if (excelData == null) {
            throw new ExcelParseException('Excel Blob is null');
        }

        try {
            // .xlsx files are ZIP archives — attempt OOXML parse first
            return parseXlsx(excelData);
        } catch (ExcelParseException ex) {
            // If OOXML parse fails (e.g. legacy .xls binary format),
            // fall back to ASCII text extraction
            return extractAsciiText(excelData);
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // XLSX (OOXML / ZIP) PARSER
    // ─────────────────────────────────────────────────────────────────────────

    /**
     * Parse a .xlsx (OOXML) file.
     *
     * .xlsx is a ZIP containing XML files:
     *   xl/sharedStrings.xml  — string lookup table
     *   xl/worksheets/sheet1.xml — cell references + values
     *
     * Salesforce does not have a native ZIP library, so we use the
     * ZipReader pattern via Blob string manipulation on the base64
     * representation to locate and extract the XML parts.
     *
     * For production use, deploy the open-source Apex Zip library
     * (zippex / apex-zip) via Unlocked Package, which provides
     * ZipReader.getEntry(filename) → Blob.
     * Reference: https://github.com/pdalcol/Zippex
     *
     * If Zippex is available in the org this method uses it;
     * otherwise it uses a header-scan fallback.
     */
    private static String parseXlsx(Blob xlsxData) {
        String base64 = EncodingUtil.base64Encode(xlsxData);

        // Validate ZIP magic bytes (PK\x03\x04 → base64 prefix 'UEsD')
        if (!base64.startsWith('UEsD')) {
            throw new ExcelParseException('Not a valid ZIP/XLSX file');
        }

        List<String> sharedStrings = new List<String>();
        String sheetXml = '';

        // ── Try Zippex (if installed as an unlocked package) ──
            try {
                // Instantiate Zippex directly using the Blob constructor
                Zippex myZippex = new Zippex(xlsxData);

                // Zippex.getFileNames() → Set<String>
                Set<String> fileNames = myZippex.getFileNames();

                // Extract sharedStrings.xml
                if (fileNames.contains('xl/sharedStrings.xml')) {
                    Blob ssBlob = myZippex.getFile('xl/sharedStrings.xml');
                    sharedStrings = parseSharedStrings(ssBlob != null ? ssBlob.toString() : '');
                }

                // Extract sheet1.xml (try common names)
                String sheetEntry = 'xl/worksheets/sheet1.xml';
                if (!fileNames.contains(sheetEntry)) {
                    for (String fn : fileNames) {
                        if (fn.startsWith('xl/worksheets/sheet')) {
                            sheetEntry = fn;
                            break;
                        }
                    }
                }
                Blob sheetBlob = myZippex.getFile(sheetEntry);
                sheetXml = sheetBlob != null ? sheetBlob.toString() : '';

            } catch (Exception e) {
                // Zippex not available or failed → fall back to base64 scan
                sharedStrings = extractXmlFromBase64(base64, 'sharedStrings');
                sheetXml      = extractSheetXmlFromBase64(base64);
            }

        return sheetXmlToCsv(sheetXml, sharedStrings);
    }

    // ─────────────────────────────────────────────────────────────────────────
    // XML PARSING HELPERS
    // ─────────────────────────────────────────────────────────────────────────

    /**
     * Parse xl/sharedStrings.xml into an ordered List<String>.
     * Each <si><t>value</t></si> block becomes one entry.
     *
     * Sample sharedStrings.xml:
     *   <sst><si><t>Medicine Name</t></si><si><t>Metformin</t></si></sst>
     */
    private static List<String> parseSharedStrings(String xml) {
        List<String> strings = new List<String>();
        if (String.isBlank(xml)) return strings;

        Integer pos = 0;
        while (pos < xml.length()) {
            Integer siStart = xml.indexOf('<si>', pos);
            if (siStart == -1) break;
            Integer siEnd = xml.indexOf('</si>', siStart);
            if (siEnd == -1) break;

            String siBlock = xml.substring(siStart + 4, siEnd);
            // Concatenate all <t> segments (handles rich text runs <r><t>)
            String value = '';
            Integer tPos = 0;
            while (tPos < siBlock.length()) {
                Integer tStart = siBlock.indexOf('<t', tPos);
                if (tStart == -1) break;
                Integer tClose = siBlock.indexOf('>', tStart);
                if (tClose == -1) break;
                Integer tEnd = siBlock.indexOf('</t>', tClose);
                if (tEnd == -1) break;
                value += siBlock.substring(tClose + 1, tEnd);
                tPos = tEnd + 4;
            }
            strings.add(xmlDecode(value));
            pos = siEnd + 5;
        }
        return strings;
    }

    /**
     * Convert sheet1.xml cell grid into CSV.
     *
     * Relevant XML structure:
     *   <sheetData>
     *     <row r="1">
     *       <c r="A1" t="s"><v>0</v></c>   ← shared string index
     *       <c r="B1"><v>500</v></c>         ← inline number
     *       <c r="C1" t="inlineStr"><is><t>text</t></is></c>
     *     </row>
     *   </sheetData>
     */
    private static String sheetXmlToCsv(String xml, List<String> sharedStrings) {
        if (String.isBlank(xml)) {
            throw new ExcelParseException('Sheet XML is empty');
        }

        // Isolate <sheetData>...</sheetData>
        Integer sdStart = xml.indexOf('<sheetData');
        Integer sdEnd   = xml.indexOf('</sheetData>');
        if (sdStart == -1 || sdEnd == -1) {
            throw new ExcelParseException('No sheetData element found');
        }
        String sheetData = xml.substring(sdStart, sdEnd + 12);

        List<String> csvRows = new List<String>();
        Integer rowPos = 0;

        while (rowPos < sheetData.length()) {
            Integer rowStart = sheetData.indexOf('<row ', rowPos);
            if (rowStart == -1) break;
            Integer rowEnd = sheetData.indexOf('</row>', rowStart);
            if (rowEnd == -1) break;

            String rowBlock = sheetData.substring(rowStart, rowEnd + 6);
            List<String> cells = new List<String>();

            // ── Parse each <c ...> cell ──
            Integer cellPos = 0;
            while (cellPos < rowBlock.length()) {
                Integer cStart = rowBlock.indexOf('<c ', cellPos);
                if (cStart == -1) break;

                // Find end of this cell element
                Integer cEnd = rowBlock.indexOf('</c>', cStart);
                if (cEnd == -1) break;
                String cellBlock = rowBlock.substring(cStart, cEnd + 4);

                // Determine cell type (t attribute)
                String cellType = extractAttribute(cellBlock, 't');
                String cellValue = '';

                if (cellType == 's') {
                    // Shared string → look up index
                    String vText = extractTagValue(cellBlock, 'v');
                    if (String.isNotBlank(vText)) {
                        Integer idx = Integer.valueOf(vText.trim());
                        if (idx >= 0 && idx < sharedStrings.size()) {
                            cellValue = sharedStrings.get(idx);
                        }
                    }
                } else if (cellType == 'inlineStr') {
                    // Inline string in <is><t>
                    cellValue = extractTagValue(cellBlock, 't');
                } else {
                    // Number, date, boolean, formula result
                    cellValue = extractTagValue(cellBlock, 'v');
                    if (String.isBlank(cellValue)) {
                        // Try formula cached result
                        cellValue = extractTagValue(cellBlock, 'f');
                    }
                }

                cells.add(csvEscape(cellValue != null ? cellValue.trim() : ''));
                cellPos = cEnd + 4;
            }

            if (!cells.isEmpty()) {
                csvRows.add(String.join(cells, ','));
            }
            rowPos = rowEnd + 6;
        }

        if (csvRows.isEmpty()) {
            throw new ExcelParseException('No rows extracted from sheet XML');
        }
        return String.join(csvRows, '\n');
    }

    // ─────────────────────────────────────────────────────────────────────────
    // BASE64 XML EXTRACTION FALLBACK (no Zippex)
    // ─────────────────────────────────────────────────────────────────────────

    /**
     * Scan base64 encoded XLSX for a known XML filename pattern.
     * Decodes surrounding block and searches for the XML content.
     * This is a best-effort approach when Zippex is unavailable.
     */
    private static List<String> extractXmlFromBase64(
            String base64, String partName) {
        // Encode the filename to locate it in base64 stream
        String marker = EncodingUtil.base64Encode(
            Blob.valueOf(partName + '.xml'));
        // Trim trailing '=' padding for searching
        marker = marker.removeEnd('=').removeEnd('=');

        Integer markerPos = base64.indexOf(marker.left(20));
        if (markerPos == -1) return new List<String>();

        // Decode a window around the marker position
        Integer windowStart = Math.max(0, markerPos - 100);
        // Align to 4-char base64 boundary
        windowStart = windowStart - Math.mod(windowStart, 4);
        Integer windowEnd = Math.min(base64.length(),
            markerPos + 50000); // up to ~37KB window
        windowEnd = windowEnd - Math.mod(windowEnd, 4);

        try {
            String decoded = EncodingUtil.base64Decode(
                base64.substring(windowStart, windowEnd)).toString();
            Integer xmlStart = decoded.indexOf('<?xml');
            if (xmlStart == -1) xmlStart = decoded.indexOf('<sst');
            if (xmlStart == -1) return new List<String>();
            Integer xmlEnd = decoded.indexOf('</sst>');
            if (xmlEnd == -1) return new List<String>();
            return parseSharedStrings(decoded.substring(xmlStart, xmlEnd + 6));
        } catch (Exception e) {
            return new List<String>();
        }
    }

    private static String extractSheetXmlFromBase64(String base64) {
        // Look for sheet1.xml block
        String sheetMarker = EncodingUtil.base64Encode(
            Blob.valueOf('sheet1.xml'));
        sheetMarker = sheetMarker.removeEnd('=').removeEnd('=').left(16);

        Integer markerPos = base64.indexOf(sheetMarker);
        if (markerPos == -1) {
            // Try generic 'sheetData' marker
            String sdMarker = EncodingUtil.base64Encode(
                Blob.valueOf('<sheetData'));
            sdMarker = sdMarker.removeEnd('=').removeEnd('=').left(12);
            markerPos = base64.indexOf(sdMarker);
        }
        if (markerPos == -1) {
            throw new ExcelParseException('Cannot locate sheet XML in file');
        }

        Integer windowStart = Math.max(0, markerPos - 200);
        windowStart = windowStart - Math.mod(windowStart, 4);
        Integer windowEnd   = Math.min(base64.length(), markerPos + 200000);
        windowEnd = windowEnd - Math.mod(windowEnd, 4);

        try {
            String decoded = EncodingUtil.base64Decode(
                base64.substring(windowStart, windowEnd)).toString();
            // Find sheetData
            Integer sdStart = decoded.indexOf('<sheetData');
            Integer sdEnd   = decoded.indexOf('</sheetData>');
            if (sdStart == -1 || sdEnd == -1) {
                throw new ExcelParseException('sheetData not found in decoded block');
            }
            return decoded.substring(sdStart, sdEnd + 12);
        } catch (ExcelParseException ep) {
            throw ep;
        } catch (Exception e) {
            throw new ExcelParseException('Sheet XML decode failed: ' + e.getMessage());
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // LEGACY .XLS FALLBACK — ASCII TEXT EXTRACTION
    // ─────────────────────────────────────────────────────────────────────────

    /**
     * Extract readable ASCII runs from a binary .xls (BIFF) file.
     * The BIFF format stores cell strings as length-prefixed byte arrays.
     * This does NOT fully parse BIFF records; it scans for printable
     * ASCII sequences of length >= 3 as a best-effort prescription parser.
     *
     * Output: printable strings joined by newlines — sufficient for the
     *         Einstein Prompt to identify medicine names, dosages, etc.
     */
    private static String extractAsciiText(Blob data) {
        String base64 = EncodingUtil.base64Encode(data);
        // Decode in 60KB chunks to stay within heap limits
        Integer chunkSize = 80000; // base64 chars → ~60KB decoded
        List<String> textRuns = new List<String>();

        for (Integer i = 0; i < base64.length(); i += chunkSize) {
            Integer exlend = Math.min(i + chunkSize, base64.length());
            // Align to base64 boundary
            exlend = exlend - Math.mod(exlend, 4);
            if (exlend <= i) break;

            try {
                String chunk = EncodingUtil.base64Decode(
                    base64.substring(i, exlend)).toString();

                // Extract ASCII runs (printable chars, min length 3)
                String current = '';
                for (Integer j = 0; j < chunk.length(); j++) {
                    Integer cp = chunk.charAt(j);
                    // Printable ASCII range 32–126, plus tab(9), newline(10)
                    if ((cp >= 32 && cp <= 126) || cp == 9 || cp == 10) {
                        current += chunk.substring(j, j + 1);
                    } else {
                        if (current.trim().length() >= 3) {
                            textRuns.add(current.trim());
                        }
                        current = '';
                    }
                }
                if (current.trim().length() >= 3) {
                    textRuns.add(current.trim());
                }
            } catch (Exception e) {
                // Skip undecodable chunk
            }
        }

        if (textRuns.isEmpty()) {
            throw new ExcelParseException(
                'Could not extract any text from Excel file. ' +
                'Ensure the file is a valid .xlsx or .xls document.');
        }

        // Deduplicate consecutive identical runs and join
        List<String> deduped = new List<String>();
        String prev = null;
        for (String run : textRuns) {
            if (run != prev && run.length() >= 3) {
                deduped.add(run);
                prev = run;
            }
        }
        return String.join(deduped, '\n');
    }

    // ─────────────────────────────────────────────────────────────────────────
    // XML UTILITY HELPERS
    // ─────────────────────────────────────────────────────────────────────────

    /** Extract the text content of the first occurrence of <tagName>...</tagName> */
    private static String extractTagValue(String xml, String tagName) {
        String openTag  = '<' + tagName + '>';
        String closeTag = '</' + tagName + '>';
        Integer exlstart = xml.indexOf(openTag);
        if (exlstart == -1) {
            // Try self-closing with attributes: <tagName attr="...">
            openTag = '<' + tagName + ' ';
            exlstart   = xml.indexOf(openTag);
            if (exlstart == -1) return '';
            Integer gt = xml.indexOf('>', exlstart);
            if (gt == -1) return '';
            exlstart = gt; // move past >
        } else {
            exlstart += openTag.length();
        }
        Integer exlend = xml.indexOf(closeTag, exlstart);
        if (exlend == -1) return '';
        return xml.substring(exlstart, exlend);
    }

    /** Extract the value of a named XML attribute from an element opening tag */
    private static String extractAttribute(String element, String attrName) {
        String search = attrName + '="';
        Integer exlstart = element.indexOf(search);
        if (exlstart == -1) return '';
        exlstart += search.length();
        Integer exlend = element.indexOf('"', exlstart);
        if (exlend == -1) return '';
        return element.substring(exlstart, exlend);
    }

    /** Decode common XML entities */
    private static String xmlDecode(String s) {
        if (String.isBlank(s)) return s;
        return s.replace('&amp;',  '&')
                .replace('&lt;',   '<')
                .replace('&gt;',   '>')
                .replace('&quot;', '"')
                .replace('&apos;', '\'');
    }

    /** Escape a cell value for CSV (wrap in quotes if it contains comma/quote/newline) */
    private static String csvEscape(String value) {
        if (String.isBlank(value)) return '';
        if (value.contains(',') || value.contains('"') || value.contains('\n')) {
            return '"' + value.replace('"', '""') + '"';
        }
        return value;
    }

    // ─────────────────────────────────────────────────────────────────────────
    // CUSTOM EXCEPTION
    // ─────────────────────────────────────────────────────────────────────────

    public class ExcelParseException extends Exception {}
}