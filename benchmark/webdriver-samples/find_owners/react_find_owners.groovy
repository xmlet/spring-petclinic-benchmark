import org.openqa.selenium.By
import org.openqa.selenium.support.ui.WebDriverWait
import java.time.Duration

def wait = new WebDriverWait(WDS.browser, Duration.ofSeconds(100), Duration.ofMillis(10))
def port = WDS.vars.get('REACT_CLIENT_PORT') ?: '4444'

// 1. Load the find owners page (full page load)
WDS.browser.get("http://127.0.0.1:${port}/owners/list")
wait.until({ d ->
    try {
        d.findElement(By.xpath("//h2[text()='Find Owners']")).isDisplayed()
    } catch (e) { false }
})

// 2. Focus the field and insert the complete query in one input event.
def filterInput = WDS.browser.findElement(By.cssSelector("input[name='filter']"))
filterInput.click()
WDS.browser.executeCdpCommand('Input.insertText', [text: 'es'])

// 3. verify table size is 2
wait.until({ d ->
    try {
        def rows = d.findElements(By.cssSelector("table.table-striped tbody tr"))
        rows.size() == 2
    } catch (e) { false }
})

// 4. verify names are: Maria Escobito and Carlos Estaban
def rows = WDS.browser.findElements(By.cssSelector("table.table-striped tbody tr"))
def names = rows.collect { row ->
    row.findElement(By.xpath(".//td[1]/a")).getText()
}
def found1 = names.contains("Maria Escobito")
def found2 = names.contains("Carlos Estaban")

WDS.sampleResult.setResponseData("Owners with 'es' listed: $names")
WDS.sampleResult.setDataType(org.apache.jmeter.samplers.SampleResult.TEXT)
WDS.sampleResult.setSuccessful(found1 && found2)
