// With only the Command Line Tools, a file that imports both Testing and Foundation fails to build
// (the _Testing_Foundation overlay ships without its module). Test files get Foundation from here.
@_exported import Foundation
