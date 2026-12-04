import std/unittest
import ngum/components
import tea/mouse

suite "components":
  test "select index is clamped":
    var s = select(@[SelectItem(label: "a", value: "1"),
                     SelectItem(label: "b", value: "2")])
    s.setSelectedIndex(99)
    check s.selectedIndex == 1
    s.setSelectedIndex(-5)
    check s.selectedIndex == 0

  test "empty select keeps index zero":
    var s = select()
    s.setSelectedIndex(7)
    check s.selectedIndex == 0
    check s.selectedValue() == ""

  test "list index is clamped":
    var l = list(@[ListItem(label: "a"), ListItem(label: "b"), ListItem(label: "c")])
    l.selectIndex(9)
    check l.selectedIndex == 2
    l.selectIndex(-1)
    check l.selectedIndex == 0

  test "mouseSelect respects scroll offset":
    var l = list(@[ListItem(label: "a"), ListItem(label: "b"), ListItem(label: "c")])
    check l.mouseSelect(MouseEvent(kind: mePress, button: mbLeft, col: 0, row: 1,
                                   valid: true))
    check l.selectedIndex == 1
    var scrolled = list(@[ListItem(label: "a"), ListItem(label: "b"), ListItem(label: "c")])
    check scrolled.mouseSelect(MouseEvent(kind: mePress, button: mbLeft, col: 0,
                                          row: 0, valid: true), top = 2)
    check scrolled.selectedIndex == 2

  test "mouseSelect ignores invalid or out-of-range events":
    var l = list(@[ListItem(label: "a")])
    check not l.mouseSelect(MouseEvent(kind: mePress, button: mbLeft, col: 0, row: 0))
    check not l.mouseSelect(MouseEvent(kind: mePress, button: mbLeft, col: 0, row: 5,
                                       valid: true))
    check not l.mouseSelect(MouseEvent(kind: mePress, button: mbRight, col: 0, row: 0,
                                       valid: true))
