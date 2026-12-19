import FolioCore

extension Notebook {
    static func starterLibrary() -> FolioLibrary {
        let personal = FolioFolder(name: "Personal")
        let work = FolioFolder(name: "Work")
        let ideas = FolioFolder(name: "Ideas")

        let welcome = """
        A quiet place for your thoughts. Everything you write here saves automatically on this Mac.

        Make it yours
        ☐ Click a checkbox to tick it off
        ☐ Write your first note with ⌘N
        ☐ Pin a note to keep it at the top

        A few shortcuts
        ⌘F\tSearch your notes
        ⌘B\tMake selected text bold
        ⇧⌘F\tHide the sidebars to focus

        You can edit or delete any of these starter notes.
        """
        let weekly = """
        What would make this a good week?

        Top priorities
        ☐\(" ")
        ☐\(" ")
        ☐\(" ")

        Things to remember
        •\(" ")

        A win to celebrate
        """
        let project = """
        A place to collect sparks for the next project.

        The idea

        Who would this help?

        What could I try in an afternoon?
        """
        let meeting = """
        Date and attendees

        Agenda
        •\(" ")

        Decisions
        •\(" ")

        Next steps
        ☐\(" ")
        """
        let notes = [
            FolioNote(title: "Welcome to Folio", body: welcome, rtf: EditorController.initialRTF(for: welcome), isPinned: true),
            FolioNote(title: "Meeting notes", body: meeting, rtf: EditorController.initialRTF(for: meeting), folderID: work.id),
            FolioNote(title: "Project ideas", body: project, rtf: EditorController.initialRTF(for: project), folderID: ideas.id),
            FolioNote(title: "Weekly plan", body: weekly, rtf: EditorController.initialRTF(for: weekly), folderID: personal.id)
        ]
        return FolioLibrary(notes: notes, folders: [personal, work, ideas])
    }
}
