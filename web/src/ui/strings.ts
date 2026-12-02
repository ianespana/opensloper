// The web apps' user-visible text, with one source with the desktop's
// (issue #156): an entry names the Pascal resourcestring that holds it, as
// Unit.rsName, and loadStrings puts the text the engine gives in its place
// (editor_strings), so a translation is made once. A template is a function
// that fills its resourcestring's %s and %d (fill), as Pascal's Format does.
// Text shown before the engine has loaded stays written here. Text the engine
// gives in its answers (tool captions and hints, snaps, reasons) comes
// already in words.

// The resourcestrings' text by name, in lower case as the RTL lists them
const TEXT = new Map<string, string>();
// An entry naming a resourcestring rather than holding text
const RESOURCE_NAME = /^Sloper(?:\.\w+)+\.rs\w+$/;

// Fills a Pascal Format template: %s and %d in turn, %n:s by index, %.ng to n
// significant figures, %% a percent sign. A missing argument leaves the
// specifier as it is, so the slip shows rather than vanishing.
export function format(template: string, args: readonly (string | number)[]): string {
  let next = 0;
  return template.replace(
    /%(?:(\d+):)?(?:\.(\d+))?([sdgf%])/g,
    (whole, index: string | undefined, precision: string | undefined, kind: string) => {
      if (kind === '%') {
        return '%';
      }
      const at = index === undefined ? next : Number(index);
      next = at + 1;
      const value = args[at];
      if (value === undefined) {
        return whole;
      }
      if (typeof value === 'string') {
        return value;
      }
      if (kind === 'd') {
        return String(Math.trunc(value));
      }
      return precision === undefined ? String(value) : String(Number(value.toPrecision(Number(precision))));
    },
  );
}

// The text of the resourcestring Name, filled with Args
export function fill(name: string, ...args: (string | number)[]): string {
  return format(TEXT.get(name.toLowerCase()) ?? name, args);
}

// Puts each resourcestring's text in place of its name, wherever it sits in
// Table: in an entry, a list or a table of captions
function putText(table: object): void {
  for (const key of Object.keys(table)) {
    const value: unknown = Reflect.get(table, key);
    if (typeof value === 'string' && RESOURCE_NAME.test(value)) {
      Reflect.set(table, key, TEXT.get(value.toLowerCase()) ?? value);
    } else if (typeof value === 'object' && value !== null) {
      putText(value);
    }
  }
}

// Asks the engine for the resourcestrings' text and puts it in STRINGS; call
// once the engine has loaded, before anything shows its text
export async function loadStrings(engine: { call(method: string): Promise<Record<string, unknown>> }): Promise<void> {
  const answer = await engine.call('editor_strings');
  const strings = answer.strings;
  if (typeof strings === 'object' && strings !== null) {
    for (const [name, text] of Object.entries(strings)) {
      if (typeof text === 'string') {
        TEXT.set(name, text);
      }
    }
  }
  putText(STRINGS);
}

export const STRINGS = {
  appName: 'OpenSloper',
  loading: 'Loading the engine…',
  untitled: 'Sloper.Editor.Captions.rsUntitled',
  open: 'Sloper.Core.IconSet.rsIconOpen',
  openHint: 'Open a pattern, with its measurement file if you have it',
  measurements: 'Measurements…',
  measurementsHint: 'Choose the measurement file for the pattern',
  measurementsBoxHint: "Open, start or edit the pattern's measurement set",
  openSet: 'Sloper.Core.IconSet.rsIconOpenSet',
  newSet: 'Sloper.Core.IconSet.rsIconNewSet',
  newSetHint: 'Start an empty measurement set for the pattern, filled in the Measurements tab',
  editSet: 'Sloper.Core.IconSet.rsIconEditSet',
  editSetHint: 'Open the measurement set in the Measurements app, in a new tab, checked against this pattern',
  noSetToEdit: 'The pattern has no measurement set to edit: open or start one first',
  saveSetEditsFirst: 'Save or revert the measurement edits in bold first',
  setSavedElsewhere: (name: string): string =>
    `${name} was saved in the Measurements app. Drop the measurement edits in bold here and use it?`,
  setReloaded: (name: string): string => `Measurements from ${name}, as the Measurements app saved it`,
  save: 'Sloper.Core.IconSet.rsIconSave',
  saveHint: 'Download the pattern file',
  saveToFileHint: 'Save the pattern to its file',
  saveAs: 'Save as…',
  saveAsHint: 'Save the pattern to another file',
  saved: (name: string): string => `Saved ${name}`,
  importStamp: 'Import SVG Stamp…',
  stampTooLarge: (limit: number): string => fill('Sloper.Core.SvgImport.rsSvgTooLarge', limit),
  stampAdded: (name: string): string => `Added the stamp ${name}`,
  stampWarnings: (warnings: string[]): string =>
    `The stamp was added, drawn differently from the file:\n\n${warnings.join('\n')}`,
  exportDraft: 'Export SVG',
  exportDraftHint: 'Download the draft as SVG, as the canvas shows it',
  exportedDraft: (name: string): string => `Downloaded ${name}`,
  print: 'Sloper.Core.IconSet.rsIconPrint',
  printHint: 'Print the pieces at full size, tiled on pages',
  printTitle: 'Sloper.Editor.Captions.rsPrintTitle',
  printAbout:
    'Every piece is laid out and tiled on pages at full size, with a cover showing a test square and how the pages ' +
    'join, as the publish app prints a new layout. Print the PDF at 100% (actual size), and check the test square.',
  printPaper: 'Sloper.Editor.Captions.rsPaper',
  printOpen: 'Open to print',
  printOpenHint: 'Open the PDF in the browser, to print from there',
  printDownload: 'Download PDF',
  printDownloadHint: 'Download the PDF to print later or take to a print shop',
  printClose: 'Close',
  printMaking: 'Making the PDF…',
  printOpened: 'The PDF opened in a new tab: print it at 100% (actual size)',
  printDownloaded: (name: string): string => `Downloaded ${name}: print it at 100% (actual size)`,
  printBlocked: (name: string): string => `The browser would not open a tab, so ${name} was downloaded instead`,
  writeRefused: (name: string): string => `OpenSloper was not allowed to write ${name}`,
  // The kinds of file the pickers offer
  patternFiles: 'OpenSloper pattern',
  measurementFiles: 'OpenSloper measurements',
  layoutFileType: 'OpenSloper layout',
  // When the measurement file is not among those the browser lets the page read
  findMeasurements: (file: string): string =>
    `The pattern uses the measurement file ${file}: find it in the folder that holds them, or choose it with Measurements…`,
  findMeasurementsButton: 'Find it…',
  // A new version of the app, which the service worker has ready
  update: 'Update',
  updateHint: 'A new version of OpenSloper is ready: reload into it. Work not saved is kept and offered again.',
  // Work in progress a closed tab left
  workLeftOver: (name: string, when: string): string => `Unsaved work on ${name} from ${when} was kept`,
  workOpen: 'Open it',
  workDiscard: 'Discard',
  workOpened: (name: string): string => `Opened the unsaved work on ${name}; save it to keep it`,
  discardChanges: 'The pattern has changes not saved. Drop them?',
  undo: 'Sloper.Core.IconSet.rsIconUndo',
  redo: 'Sloper.Core.IconSet.rsIconRedo',
  delete: 'Sloper.Editor.SelectionEdits.rsSelectionDelete',
  cut: 'Cut',
  cutHint: (keys: string): string => `Cut the selected points and edges (${keys})`,
  copy: 'Sloper.Core.IconSet.rsIconCopy',
  copyHint: (keys: string): string => `Copy the selected points and edges (${keys})`,
  paste: 'Sloper.Editor.SelectionEdits.rsSelectionPaste',
  pasteHint: (keys: string): string => `Paste copies of what was copied (${keys})`,
  nothingToPaste: 'Nothing to paste: copy points and edges first',
  deleteHint: 'Delete the selected objects (Delete)',
  deleteTitle: 'Sloper.Editor.SelectionEdits.rsSelectionDelete',
  deleteAll: 'Sloper.Editor.DeleteChoice.rsDeleteAll',
  deleteDetach: 'Sloper.Editor.DeleteChoice.rsDeleteDetach',
  deleteCancel: 'Sloper.Editor.DeleteChoice.rsDeleteCancel',
  addSeams: 'Add Seams',
  newPatternMade: (units: string): string => `New pattern in ${units}`,
  publish: 'Sloper.Core.IconSet.rsIconPublish',
  publishHint: 'Lay out and print the pattern in the Publish app, in a new tab',
  tabBlocked: 'The browser blocked the new tab: allow pop-ups for this site and try again',
  undoStep: (step: string): string => `Undo ${step}`,
  redoStep: (step: string): string => `Redo ${step}`,
  fit: 'Fit',
  fitHint: 'Sloper.Core.Shortcuts.rsKeyFit',
  trueSize: 'Sloper.Core.IconSet.rsIconTrueSize',
  trueSizeHint: "Show the pattern at its real size, by the browser's idea of the screen",
  rulers: 'Sloper.Core.IconSet.rsIconRulers',
  dependents: 'Sloper.Core.IconSet.rsIconDependents',
  dependentsHint: 'Show arrows to objects that read the selection or hovered object',
  pieceFills: 'Sloper.Core.IconSet.rsIconPieceFills',
  pieceFillsHint: 'Sloper.Core.IconSet.rsIconPieceFillsText',
  annotations: 'Sloper.Core.IconSet.rsIconAnnotations',
  annotationsHint: 'Sloper.Core.IconSet.rsIconAnnotationsText',
  problemHalos: 'Problem Marks',
  problemHalosHint: 'Mark the objects with problems on the canvas',
  rulersHint: (keys: string): string => `Show or hide the rulers (${keys})`,
  drawAs: 'Draw as',
  pieceView: 'Sloper.Core.IconSet.rsIconMenuPieces',
  changeTo: 'Change to',
  drawRoleHint: 'Sloper.Editor.Captions.rsDrawRoleHint',
  labelsHint: 'Which objects are labelled',
  selectNext: 'Sloper.Core.IconSet.rsIconSelectNext',
  selectNextHint: (keys: string): string => `Select the next object the Objects tab lists (${keys})`,
  selectPrevious: 'Sloper.Core.IconSet.rsIconSelectPrevious',
  selectPreviousHint: (keys: string): string => `Select the object before (${keys})`,
  piecesBox: 'Pieces…',
  piecesBoxHint: 'Hide, isolate or stack the selected pieces',
  piecesBoxHidden: (count: number): string => (count === 1 ? '1 piece hidden' : `${String(count)} pieces hidden`),
  piecesBoxIsolated: (name: string): string => `${name} isolated`,
  toolsBox: 'Tools…',
  toolsBoxHint: 'What can be done with the selected objects',
  changePointTo: 'Change point to…',
  changePointHint:
    'Change the first selected point to another type, placed from the other selected objects in the order you selected them',
  labelsContextual: 'Labels: contextual',
  labelsAll: (holdKeys: string): string => `Labels: all (hold ${holdKeys})`,
  labelsNone: 'Labels: none',
  opened: (name: string, objects: number): string => `Opened ${name}: ${String(objects)} objects`,
  needsMeasurements: (file: string): string =>
    `The pattern uses the measurement file ${file}: choose it with Measurements…`,
  measurementsUsed: (name: string): string => `Measurements from ${name}`,
  notAPattern: (name: string): string => `${name} is not a pattern file (.sloper)`,
  failed: (reason: string): string => `Something went wrong: ${reason}`,
  examples: 'Examples…',
  examplesHint: 'Open an example pattern from the user guide, with its measurements',
  // The example patterns, by their place in examples/, as the user guide names them
  exampleCaptions: [
    ['skirt-block/skirt-block.sloper', 'Skirt block (tutorial)'],
    ['skirt-block/skirt-darts.sloper', 'Skirt block: darts'],
    ['skirt-block/skirt-zip.sloper', 'Skirt block: zip'],
    ['skirt-block/skirt-hem.sloper', 'Skirt block: hem'],
    ['bodice-block/bodice-block.sloper', 'Bodice block (tutorial)'],
    ['bodice-block/bodice-facing.sloper', 'Bodice block: facing'],
    ['bodice-block/bodice-buttons.sloper', 'Bodice block: buttons'],
    ['bodice-curve-paths/bodice-curve-paths.sloper', 'Bodice block with curve paths'],
    ['circle-skirt/circle-skirt.sloper', 'Circle skirt'],
    ['tote-bag/tote-bag.sloper', 'Tote bag'],
    ['card-wallet/card-wallet.sloper', 'Card wallet'],
  ],
  exampleMissing: (name: string): string => `The example ${name} could not be fetched`,
  // The side panel's tabs
  showSidePanel: 'Show side panel',
  hideSidePanel: 'Hide side panel',
  tabProperties: 'Sloper.Core.IconSet.rsIconTabProperties',
  tabObjects: 'Sloper.Core.IconSet.rsIconTabObjects',
  tabVariables: 'Sloper.Core.IconSet.rsIconTabVariables',
  tabMeasurements: 'Sloper.Core.IconSet.rsIconTabMeasurements',
  tabFeatures: 'Sloper.Core.IconSet.rsIconTabFeatures',
  tabMaterials: 'Sloper.Core.IconSet.rsIconTabMaterials',
  tabGarment: 'Sloper.Core.IconSet.rsIconTabGarment',
  tabProblems: 'Sloper.Core.IconSet.rsIconProblems',
  tabProblemsCount: (count: number): string => `Problems (${String(count)})`,
  // The Problems tab
  problemsNone: 'Sloper.Editor.Captions.rsProblemsNone',
  // The Garment tab, as the desktop's Sloper.UI.GarmentPanel
  garmentAllMaterials: 'Sloper.Editor.Captions.rsGarmentAllMaterials',
  garmentMaterialHint: 'Sloper.Editor.Captions.rsGarmentMaterialHint',
  garmentFollow: 'Sloper.Editor.Captions.rsGarmentFollow',
  garmentFollowHint: 'Sloper.Editor.Captions.rsGarmentFollowHint',
  garmentExport: 'Sloper.Core.IconSet.rsIconExport',
  garmentExportHint: 'Download the Garment view as SVG or PNG',
  garmentExportTitle: 'Export the Garment view',
  garmentExportSVG: 'SVG, at true size',
  garmentExportPNG: 'PNG image',
  garmentPNGWidth: 'Width in pixels',
  garmentPNGWidthRange: (low: number, high: number): string => fill('Sloper.Output.DraftPNG.rsPngWidth', low, high),
  garmentExportButton: 'Export',
  garmentExportCancel: 'Sloper.Editor.DeleteChoice.rsDeleteCancel',
  garmentExported: (name: string): string => `Downloaded ${name}`,
  garmentPNGFailed: 'The browser could not draw the Garment view as PNG',
  garmentNoPieces: 'Sloper.Editor.Captions.rsGarmentNoPieces',
  garmentNoPiecesOfMaterial: 'Sloper.Editor.Captions.rsGarmentNoPiecesOfMaterial',
  // The Materials tab and dialog
  materialColour: 'Sloper.Editor.MaterialList.rsMaterialColour',
  materialName: 'Sloper.Editor.MaterialList.rsMaterialName',
  materialFill: 'Sloper.Editor.MaterialList.rsMaterialFill',
  materialAllowance: 'Sloper.Editor.MaterialList.rsMaterialAllowance',
  materialSize: 'Sloper.Editor.MaterialList.rsMaterialSize',
  materialCutList: 'Cut list',
  materialEdit: 'Edit…',
  materialEditHint: 'Sloper.Editor.Captions.rsMaterialEditHint',
  materialsTitle: 'Sloper.Core.IconSet.rsIconTabMaterials',
  materialsNew: 'Sloper.Core.IconSet.rsIconNew',
  materialsNewHint: 'Sloper.Editor.Captions.rsMaterialsNewHint',
  materialsDelete: 'Sloper.Editor.SelectionEdits.rsSelectionDelete',
  materialsDeleteHint: 'Sloper.Editor.Captions.rsMaterialsDeleteHint',
  materialsName: 'Sloper.Editor.PropertyRows.rsPropName',
  materialsColour: 'Sloper.Editor.MaterialList.rsMaterialColour',
  materialsFill: 'Sloper.Editor.MaterialList.rsMaterialFill',
  materialsAllowance: 'Sloper.Editor.MaterialList.rsMaterialAllowance',
  materialsAllowanceHint: 'Sloper.Editor.Captions.rsMaterialsAllowanceHint',
  materialsWidth: 'Width',
  materialsWidthHint: 'Sloper.Editor.Captions.rsMaterialsWidthHint',
  materialsLength: 'Length',
  materialsLengthHint: 'Sloper.Editor.Captions.rsMaterialsLengthHint',
  materialsTurns: 'Allow quarter turns (no grain)',
  materialsTurnsHint: 'Sloper.Editor.Captions.rsMaterialsTurnsHint',
  materialsFabric: 'Fabric',
  materialsFabricHint: 'Sloper.Editor.Captions.rsMaterialsFabricHint',
  materialsClose: 'Sloper.Editor.Captions.rsMaterialsClose',
  featuresApply: 'Apply',
  listSearch: 'Sloper.Editor.Captions.rsListSearch',
  objectsFilter: 'Which objects',
  objectsAll: 'Sloper.Editor.Captions.rsObjectsAll',
  objectsPoints: 'Sloper.Editor.SelectionEdits.rsSelectionGroupPoints',
  objectsEdges: 'Sloper.Editor.Captions.rsObjectsEdges',
  objectsPieces: 'Sloper.Core.IconSet.rsIconMenuPieces',
  objectsNotes: 'Sloper.Core.IconSet.rsIconTabNotes',
  objectsProblems: 'Sloper.Core.IconSet.rsIconProblems',
  columnName: 'Sloper.Editor.PropertyRows.rsPropName',
  columnOperation: 'Sloper.Editor.Captions.rsColumnOperation',
  columnValue: 'Sloper.Editor.Captions.rsColumnValue',
  columnState: 'Sloper.Editor.Captions.rsColumnState',
  columnFormulas: 'Sloper.Editor.Captions.rsColumnFormulas',
  columnFormula: 'Sloper.Editor.ObjectList.rsFieldFormula',
  columnDescription: 'Sloper.Editor.Captions.rsColumnDescription',
  variablesAdd: 'Add',
  variablesDelete: 'Sloper.Editor.SelectionEdits.rsSelectionDelete',
  variablesImport: 'Sloper.Core.IconSet.rsIconImport',
  variablesImportHint: 'Sloper.Editor.Captions.rsVariablesImportHint',
  measurementsKey: 'Sloper.Editor.Captions.rsMeasurementsKey',
  measurementsValue: 'Sloper.Editor.Captions.rsMeasurementsValue',
  measurementsMissing: 'Sloper.Editor.Captions.rsMeasurementsMissing',
  measurementsSetTitle: 'Measurement set',
  measurementsNoSet: 'Sloper.Editor.Captions.rsMeasurementsNoSet',
  measurementsSize: 'Sloper.Editor.Captions.rsMeasurementsSize',
  measurementsAdd: 'Add',
  measurementsSave: 'Sloper.Core.IconSet.rsIconSave',
  measurementsSaveHint: 'Make the edits in bold to the measurement set and save its file',
  measurementsRevert: 'Revert',
  measurementsRevertHint: 'Sloper.Editor.Captions.rsMeasurementsRevertHint',
  measurementsEdited: (key: string): string => `${key} *`,
  // A new set's file, when the pattern has no name to give it
  measurementsNewFile: 'measurements',
  measurementsTestTitle: 'Test sizes',
  measurementsTestHint: 'Sloper.Editor.Captions.rsMeasurementsTestHint',
  measurementsTest: (state: string): string => `Test size: ${state}`,
  measurementsTestOff: 'Sloper.Editor.Captions.rsMeasurementsTestOff',
  measurementsTestOn: (percent: string): string => `${percent}%, editing paused`,
  measurementsTestPaused: 'Sloper.Editor.Captions.rsMeasurementsTestPaused',
  measurementsTestReset: 'Reset',
  // The Properties tab's formula suggestions
  suggestHint: 'Sloper.Editor.Captions.rsPropSuggestHint',
  suggestNone: (tolerance: string): string => `No formulas within ${tolerance}; the nearest:`,
  suggestSizeRange: (first: string, last: string, range: string): string => `${first}–${last}: ${range}`,
  suggestNoValue: 'Sloper.Editor.SuggestionGrade.rsGradeNoValue',
  discardMeasurementEdits: 'The measurement edits in bold are not saved. Drop them?',
  // Shown in the title while the pattern has changes not saved
  modifiedMark: '•',
  // The Publish app, as Sloper.Publish.MainForm
  publishName: 'Sloper.Editor.Captions.rsPublishTitle',
  publishOpenHint: 'Open a layout with its patterns and measurement files, or patterns to start a layout',
  layoutFiles: 'OpenSloper layouts and patterns',
  notALayout: (name: string): string => `${name} is not a layout (.slayout) or pattern file (.sloper)`,
  layoutOpened: (name: string): string => `Opened ${name}`,
  publishExamplesHint: 'Open an example layout',
  publishExampleCircleSkirt: 'Circle skirt',
  layoutStarted: (name: string): string => `Started a layout for ${name}`,
  layoutNeedsFiles: (files: string[]): string =>
    `The layout needs ${files.join(', ')}: open them with the layout or pattern`,
  noProblems: 'Sloper.Editor.Captions.rsNoProblems',
  problemsHint: 'Sloper.Editor.Captions.rsProblemsHint',
  previewCover: 'Sloper.Editor.Captions.rsPreviewCover',
  fitPages: 'Sloper.Core.IconSet.rsIconFitPages',
  fitPagesHint: 'Show every page',
  zoomIn: 'Sloper.Core.IconSet.rsIconZoomIn',
  zoomInHint: 'Zoom in on the middle',
  zoomOut: 'Sloper.Core.IconSet.rsIconZoomOut',
  zoomOutHint: 'Zoom out from the middle',
  layoutSaveHint: 'Download the layout file',
  layoutSaveToFileHint: 'Save the layout to its file',
  layoutSaveAsHint: 'Save the layout to another file',
  // When files the layout names are not among those the browser lets the page read
  layoutFindFiles: (files: string[]): string =>
    `The layout needs ${files.join(', ')}: find them in the folder that holds them, or open them with the layout`,
  layoutFindFilesButton: 'Find them…',
  layoutDiscardChanges: 'The layout has changes not saved. Drop them?',
  undoHint: 'Sloper.Core.IconSet.rsIconUndoText',
  redoHint: 'Sloper.Core.IconSet.rsIconRedoText',
  exportPdf: 'Export PDF',
  exportPdfHint: 'Download the layout as a PDF',
  exportSvg: 'Export SVG',
  exportSvgHint: 'Download the layout as SVG: true size, pieces where they lie',
  exportDxf: 'Export DXF',
  exportDxfHint: 'Download the layout as DXF-AAMA, for pattern software',
  downloaded: (name: string): string => `Downloaded ${name}`,
  // The Publish app's Zoom Area, as the desktop's
  zoomArea: 'Sloper.Core.IconSet.rsIconZoomArea',
  zoomAreaHint: 'Drag a box on the pages to zoom to it',
  zoomAreaStatus: 'Sloper.Editor.Captions.rsPreviewZoomAreaHint',
  // A hint with the command's keys, as the desktop's
  withShortcut: (hint: string, keys: string): string => `${hint} (${keys})`,
  // The Patterns tab, as the desktop's
  tabPatterns: 'Sloper.Core.IconSet.rsIconTabPatterns',
  patternsGroup: 'Sloper.Editor.Captions.rsPatternsLabel',
  addPattern: 'Add pattern…',
  removePattern: 'Sloper.Output.LayoutDocument.rsLayoutRemovePattern',
  sourceSet: 'Sloper.Core.IconSet.rsIconTabMeasurements',
  chooseSet: 'Choose measurements…',
  patternSet: 'Sloper.Editor.Captions.rsPatternSet',
  sourceSize: 'Sloper.Editor.Captions.rsSourceSize',
  noSet: 'None',
  sourceAdded: (count: number): string => `${String(count)} new copies in the tray`,
  // The Materials tab, as the desktop's; its name is the design app's tab's
  needMaterial: 'Sloper.Editor.MaterialList.rsMaterialName',
  needSize: 'Sloper.Editor.Captions.rsNeedSize',
  needCopies: 'Sloper.Core.IconSet.rsIconMenuPieces',
  needNeeded: 'Sloper.Editor.Captions.rsNeedNeeded',
  needNotes: 'Sloper.Core.IconSet.rsIconTabNotes',
  needNothing: 'Sloper.Editor.Captions.rsNeedNothing',
  needHow:
    'Every piece of the patterns is counted with its cut count, whatever is placed on the sheet. Each lies with its ' +
    'grainline along the material. A roll is cut folded in half lengthwise: pieces on a fold go on the fold, and a ' +
    'mirrored pair is cut from both layers at once. A sheet is cut single layer. Pieces are packed by their bounding ' +
    "boxes, 10 mm apart, so this is an estimate on the generous side. Sizes are set in the design app's Materials window.",
  // The Info tab, as the desktop's
  tabInfo: 'Sloper.Core.IconSet.rsIconTabInfo',
  showTitleBlock: 'Sloper.Editor.Captions.rsShowTitleBlock',
  everyPage: 'Sloper.Editor.Captions.rsEveryPage',
  corner: 'Sloper.Editor.Captions.rsCorner',
  cornerBottomRight: 'Sloper.Editor.Captions.rsCornerBottomRight',
  cornerBottomLeft: 'Sloper.Editor.Captions.rsCornerBottomLeft',
  cornerTopRight: 'Sloper.Editor.Captions.rsCornerTopRight',
  fieldPattern: 'Sloper.Editor.Captions.rsFieldPattern',
  fieldMeasurements: 'Sloper.Core.IconSet.rsIconTabMeasurements',
  fieldLayout: 'Sloper.Editor.Captions.rsFieldLayout',
  fieldDate: 'Sloper.Editor.Captions.rsFieldDate',
  fieldCutList: 'Sloper.Editor.Captions.rsFieldCutList',
  fieldMaterials: 'Sloper.Core.IconSet.rsIconTabMaterials',
  fieldMaterialNeeded: 'Sloper.Editor.Captions.rsFieldMaterialNeeded',
  // The Notes tab, as the desktop's
  tabNotes: 'Sloper.Core.IconSet.rsIconTabNotes',
  addNote: 'Sloper.Editor.ToolEdits.rsToolAddNote',
  chooseNote: 'Sloper.Editor.Captions.rsChooseNote',
  sheetNote: 'Sloper.Editor.Captions.rsSheetNote',
  noteHelp:
    'Fields: {pattern.name} {measurements.name} {size} {date} {page} {pages} {cutlist} {materials} {materialneeded}',
  noteSize: 'Sloper.Editor.Captions.rsNoteSize',
  noteAlign: 'Sloper.Editor.PropertyRows.rsPropNoteAlign',
  noteAlignLeft: 'Sloper.Editor.PropertyRows.rsPropNoteAlignLeft',
  noteAlignCentre: 'Sloper.Editor.PropertyRows.rsPropNoteAlignCentre',
  noteAlignRight: 'Sloper.Editor.PropertyRows.rsPropNoteAlignRight',
  noteBox: 'Sloper.Editor.PropertyRows.rsPropNoteBoxCaption',
  noteFont: 'Sloper.Editor.PropertyRows.rsPropNoteFont',
  noteFontDefault: 'Sloper.Editor.PropertyRows.rsPropFontDefault',
  noteBold: 'Sloper.Editor.PropertyRows.rsPropNoteBold',
  noteItalic: 'Sloper.Editor.PropertyRows.rsPropNoteItalic',
  deleteNote: 'Sloper.Output.LayoutDocument.rsLayoutDeleteNote',
  // The Output tab, as the desktop's
  tabOutput: 'Sloper.Core.IconSet.rsIconTabOutput',
  outputGroup: 'Sloper.Core.IconSet.rsIconTabOutput',
  outputTiled: 'Sloper.Editor.Captions.rsOutputTiled',
  outputLarge: 'Sloper.Editor.Captions.rsOutputLarge',
  outputProjector: 'Sloper.Editor.Captions.rsOutputProjector',
  outputMaterial: 'Sloper.Editor.Captions.rsOutputMaterial',
  rollWidth: 'Sloper.Editor.Captions.rsRollWidth',
  materialWidth: 'Sloper.Editor.Captions.rsMaterialWidth',
  materialLength: 'Sloper.Editor.Captions.rsMaterialLength',
  allowTurns: 'Sloper.Editor.Captions.rsAllowTurns',
  paperGroup: 'Sloper.Editor.Captions.rsPaper',
  paperCustom: 'Sloper.Editor.Captions.rsPaperCustom',
  paperWidth: 'Sloper.Editor.Captions.rsPaperWidth',
  paperHeight: 'Sloper.Editor.Captions.rsPaperHeight',
  margin: 'Sloper.Editor.Captions.rsMargin',
  overlap: 'Sloper.Editor.Captions.rsOverlap',
  marks: 'Sloper.Editor.Captions.rsMarks',
  marksDiamond: 'Sloper.Editor.Captions.rsMarksDiamond',
  marksNone: 'None',
  marksHalfCircle: 'Sloper.Editor.Captions.rsMarksHalfCircle',
  contentGroup: 'Sloper.Editor.Captions.rsContent',
  fill: 'Sloper.Editor.Captions.rsFill',
  fillNone: 'None',
  fillTint: 'Sloper.Editor.Captions.rsFillTint',
  fillHatch: 'Sloper.Editor.MaterialList.rsMaterialFillHatch',
  outputProfile: 'Sloper.Editor.Captions.rsOutputProfile',
  outputProfileAll: 'Sloper.Core.OutputProfiles.rsOutputProfileAll',
  materialLimit: 'Sloper.Editor.Captions.rsMaterialLimit',
  materialAll: 'Sloper.Editor.Captions.rsMaterialAll',
  exportGroup: 'Sloper.Editor.Captions.rsExportGroup',
  // The Publish app's Print…, as the desktop's
  layoutPrintHint: 'Print the layout at full size from the browser',
  layoutPrintAbout:
    'It prints at 100%, never scaled to fit: choose 100% or actual size in the print dialog, never fit to page. ' +
    'Measure the test square before you cut anything.',
  layoutPrintPages: (pages: number): string =>
    `${String(pages)} pages. Page 1 is the cover with the test square: print it first and measure the square, ` +
    `then pages 2 to ${String(pages)}, choosing them in the print dialog.`,
  layoutPrintOneSheet: 'The one sheet, for a large format printer, a projector or a cutting machine.',
  // The Pieces tab, as the desktop's
  tabPieces: 'Sloper.Core.IconSet.rsIconMenuPieces',
  selectedPiece: 'Sloper.Editor.Captions.rsSelectedPiece',
  turnPiece: 'Sloper.Editor.Captions.rsTurn',
  turnPieceHint: 'Turn the selected piece a quarter turn',
  flipPiece: 'Sloper.Editor.PropertyRows.rsPropFlip',
  flipPieceHint: 'Turn the selected piece over',
  unplacePiece: 'Sloper.Editor.Captions.rsRemove',
  unplacePieceHint: 'Take the selected piece off the pages, back to the tray',
  arrange: 'Sloper.Editor.Captions.rsArrange',
  trayGroup: 'Sloper.Editor.Captions.rsTrayGroup',
  trayHint: 'Sloper.Editor.Captions.rsTray',
  trayEmpty: 'Sloper.Editor.Captions.rsTrayEmpty',
  trayNoPieces: 'Sloper.Editor.Captions.rsTrayNoPieces',
  cannotPlace: 'Sloper.Output.LayoutDocument.rsLayoutCannotPlace',
  placeNew: 'Sloper.Editor.Captions.rsPlaceNew',
  placeNewHint: 'Place the pieces waiting in the tray, in rows below the others',
  placedNew: (count: number): string => `Placed ${String(count)} copies`,
  packPieces: 'Sloper.API.LayoutServer.rsLayoutChangePack',
  packPiecesHint: 'Arrange every piece close together, for the fewest pages or the shortest length',
  packedPages: (count: number, pages: number): string => `Packed ${String(count)} copies on ${String(pages)} pages`,
  packed: (count: number): string => `Packed ${String(count)} copies`,
  packLeftOut: (summary: string, leftOut: number): string =>
    `${summary}; ${String(leftOut)} did not fit on the sheet and were set below it`,
  problemCount: (count: number): string => `Problems: ${String(count)}`,
  problemCountBlocking: (count: number, blocking: number): string =>
    `Problems: ${String(count)}, ${String(blocking)} stop printing`,
  // The Measurements app, as Sloper.Measurements.MainForm
  measureApp: 'Sloper.Editor.Captions.rsMeasurementsTitle',
  measureOpenHint: 'Open a measurement set or size table (.slm)',
  measureExamplesHint: 'Open an example measurement file from the user guide',
  measureExamplePerson: 'One person (Sam)',
  measureExampleSizeTable: "Size table: women's 8 to 16",
  measureExampleSkirt: 'Skirt block tutorial',
  measureExampleBodice: 'Bodice block tutorial',
  measureSaveHint: 'Download the measurement file',
  measureSaveToFileHint: 'Save the measurement set to its file',
  measureSaveAsHint: 'Save the measurement set to another file',
  measureFileChanged: (name: string): string =>
    `${name} changed on disk. Open it again or save your edits to a different file.`,
  measureSaveRefused: 'Correct or dismiss the refused cell edits before saving.',
  measureFiles: 'OpenSloper measurements',
  measureNotASet: (name: string): string => `${name} is not a measurement file (.slm)`,
  measureOpened: (name: string): string => `Opened ${name}`,
  measureOpenFailed: (name: string, reason: string): string => `Could not open ${name}: ${reason}`,
  measureSetName: 'Sloper.Editor.PropertyRows.rsPropName',
  measureNotes: 'Sloper.Core.IconSet.rsIconTabNotes',
  measureShowIn: 'Sloper.Editor.Captions.rsShowIn',
  measureColumnKey: 'Sloper.Editor.Captions.rsColumnKey',
  measureColumnValue: 'Sloper.Editor.Captions.rsColumnValue',
  measureColumnDescription: 'Sloper.Editor.Captions.rsColumnDescription',
  measureEmpty: 'Open a measurement file (.slm) to see its measurements',
  measureAdd: 'Sloper.Editor.Captions.rsAdd',
  measureAddHint: 'Add a measurement at the end, with its key to type',
  measureDelete: 'Sloper.Editor.SelectionEdits.rsSelectionDelete',
  measureDeleteHint: 'Delete the measurement chosen',
  measureUp: 'Sloper.Editor.Captions.rsUp',
  measureUpHint: 'Move the measurement chosen up',
  measureDown: 'Sloper.Editor.Captions.rsDown',
  measureDownHint: 'Move the measurement chosen down',
  measureDeleteQuestion: (key: string): string => `Delete @${key}? Patterns using it will show it as missing.`,
  measureRenamed: (key: string, old: string): string =>
    `Renamed to @${key}. Patterns using @${old} will show it as missing`,
  measureDiscardChanges: 'The measurement set has changes that are not saved. Drop them?',
  catalogueTitle: 'Sloper.Editor.Captions.rsCatalogueTitle',
  catalogueGroup: 'Group',
  catalogueAllGroups: 'Sloper.Editor.Captions.rsAllGroups',
  catalogueGroups: {
    heights: 'Heights and lengths',
    circumferences: 'Circumferences',
    widths: 'Widths',
    arm: 'Arm',
    leg: 'Leg',
    crotch: 'Crotch',
    head: 'Head',
    hand: 'Hand',
    foot: 'Foot',
  },
  catalogueAdd: 'Sloper.Editor.Captions.rsAddKnown',
  catalogueAddHint: 'Add the measurement chosen to the set, with its key and description',
  catalogueRange: (min: string, max: string, unit: string): string => `Typically ${min} to ${max} ${unit}`,
  catalogueFailed: (reason: string): string => `The measurement catalogue could not be read: ${reason}`,
  checkPattern: 'Sloper.Core.IconSet.rsIconCheck',
  checkPatternHint: 'Sloper.Core.IconSet.rsIconCheckText',
  stopCheck: 'Sloper.Core.IconSet.rsIconStopCheck',
  stopCheckHint: 'Sloper.Core.IconSet.rsIconStopCheckText',
  checkingPattern: (name: string): string => `Checking against ${name}`,
  missingTitle: 'Sloper.Editor.Captions.rsMissingTitle',
  missingNone: (pattern: string): string => `${pattern} has everything it needs here`,
  missingSome: (pattern: string): string => `${pattern} needs these, which this file cannot give it:`,
  missingKey: (key: string): string => `@${key}`,
  missingSizes: (key: string, sizes: readonly string[]): string => `@${key}: no value for size ${sizes.join(', ')}`,
  missingFix: 'Sloper.Editor.Captions.rsMissingFix',
  missingFixHint: 'Add the measurement chosen, or go to its empty value',
  measureAddSize: 'Add size…',
  measureAddSizeHint: 'Add a size at the end of the table',
  measureRenameSize: 'Rename size…',
  measureRenameSizeHint: 'Rename the size whose column the chosen cell is in',
  measureDeleteSize: 'Sloper.Document.MeasurementDocument.rsChangeDeleteSize',
  measureDeleteSizeHint: 'Delete the size whose column the chosen cell is in, with its values',
  measureSizeLeft: 'Sloper.Editor.Captions.rsSizeLeft',
  measureSizeLeftHint: 'Move the size whose column the chosen cell is in left',
  measureSizeRight: 'Sloper.Editor.Captions.rsSizeRight',
  measureSizeRightHint: 'Move the size whose column the chosen cell is in right',
  measureSizePrompt: 'Sloper.Editor.Captions.rsSizePrompt',
  measureRenameSizePrompt: (size: string): string => `Rename size ${size}`,
  measureDeleteSizeQuestion: (size: string): string => `Delete size ${size} and its values?`,
  // Import… and Export…, as the desktop's
  seamlyImport: 'Sloper.Core.IconSet.rsIconImport',
  seamlyImportHint: 'Open a Seamly2D or Valentina measurement file (.smis, .smms, .vit, .vst) as a new set',
  seamlyNotAFile: (name: string): string => `${name} is not a Seamly2D or Valentina measurement file`,
  seamlyImported: (name: string): string => `Imported ${name}`,
  seamlyImportCounts: (count: number, translated: number, kept: number, corrected: number): string =>
    `${String(count)} measurements read: ${String(translated)} translated, ${String(kept)} kept, ${String(corrected)} corrected.`,
  seamlyImportNotes: 'Sloper.Editor.Captions.rsImportNotes',
  seamlyImportCorrected: 'Sloper.Editor.Captions.rsImportCorrected',
  seamlyImportKept: 'Sloper.Editor.Captions.rsImportKept',
  seamlyImportTranslated: 'Sloper.Editor.Captions.rsImportTranslated',
  seamlyExportMenu: 'Sloper.Core.IconSet.rsIconExport',
  seamlyExportHint: 'Download the set as a Seamly2D or Valentina measurement file',
  seamlyExportTitle: 'Export',
  seamlyExportAbout: 'Download the set as a file Seamly2D and Valentina open.',
  seamlyExport: 'Export',
  seamlyCancel: 'Sloper.Editor.DeleteChoice.rsDeleteCancel',
  seamlyClose: 'Sloper.Editor.Captions.rsClose',
  seamlyKind: (kind: string, size: string | undefined): string =>
    ({
      smms: 'Seamly2D multi-size (.smms)',
      vst: 'Valentina multi-size (.vst)',
      smis: size === undefined ? 'Seamly2D individual (.smis)' : `Seamly2D individual, size ${size} (.smis)`,
      vit: size === undefined ? 'Valentina individual (.vit)' : `Valentina individual, size ${size} (.vit)`,
    })[kind] ?? kind,
  seamlyExportFailed: (name: string, reason: string): string => `Could not export ${name}: ${reason}`,
  seamlyExported: (name: string): string => `Exported ${name}`,
};
