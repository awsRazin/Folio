async function exercise(phase) {
  const post = (value) => window.webkit.messageHandlers.folio.postMessage(value)
  const $ = (s) => document.querySelector(s)
  const button = (action) => $('[data-act="' + action + '"]')
  const wait = async (check, name) => {
    for (let n = 0; n < 160; n++) {
      if (check()) return
      await new Promise((resolve) => setTimeout(resolve, 100))
    }
    throw Error(name + ' ' + document.body.innerText.slice(-200))
  }
  try {
    if (phase === 'import') {
      await wait(
        () => $('#title').value === 'Offline lecture' && $('#canvasStatus').hidden,
        'PDF import',
      )
      $('#title').value = 'Linux class'
      $('#title').dispatchEvent(new Event('input', { bubbles: true }))
      button('tool-Laser').click()
      button('next').click()
      await wait(
        () => button('goto').innerText.includes('2 of 2') && $('#canvasStatus').hidden,
        'slide 2',
      )
      if (button('tool-Laser').getAttribute('aria-pressed') !== 'true') throw Error('Laser state lost')
      button('tool-Text').click()
      $('#drawbar [data-act=sticker]').click()
      $('[data-option=sun]').click()
      await wait(() => button('duplicate'), 'insert sticker')
      $('#pager [data-act=export]').click()
      await wait(() => $('#toast').innerText.includes('Export ready'), 'PDF export')
      $('#settings [data-act=backup]').click()
      await wait(() => $('#dialog [value=backup]'), 'backup dialog')
      $('#dialog [value=backup]').click()
      await wait(() => $('#toast').innerText.includes('Backup ready'), 'backup creation')
    } else {
      await wait(
        () => $('#title').value === 'Linux class' && $('#canvasStatus').hidden,
        'saved document',
      )
      if (!button('goto').innerText.includes('2 of 2')) throw Error('Page was not saved')
      const color = $('#marks')
        .getContext('2d')
        .getImageData(0, 0, $('#marks').width, $('#marks').height).data
      if (!color.some((c, i) => i % 4 === 3 && c > 0)) throw Error('Sticker is missing')
      button('prev').click()
      await wait(
        () => button('goto').innerText.includes('1 of 2') && $('#canvasStatus').hidden,
        'slide 1',
      )
    }
    post('done')
  } catch (e) {
    post('ERROR ' + e.message)
  }
}
