import com.googlecode.jmeter.plugins.webdriver.config.WebDriverConfig
import groovy.json.JsonSlurper

vars.remove('httpRequests')
def browser = vars.getObject(WebDriverConfig.BROWSER)
if (browser == null) {
    return
}

def start = prev.startTime / 1000.0
def end = prev.endTime / 1000.0
def parser = new JsonSlurper()
def requests = []
def current = [:]
def hopsById = [:].withDefault { [] }
def extraStatuses = [:].withDefault { [] }

// Chrome reuses the request ID across redirects. Keep each hop, and associate
// extra-info statuses in hop order: responseReceived can show 200 for a 304.
browser.manage().logs().get('performance').each { entry ->
    def event = parser.parseText(entry.message).message
    def params = event.params
    def id = params?.requestId
    def hop = current[id]

    switch (event.method) {
        case 'Network.requestWillBeSent':
            if (hop && params.redirectResponse) {
                hop.response = params.redirectResponse
                hop.expectsExtra = params.redirectHasExtraInfo == true
            }
            hop = [method: params.request.method, url: params.request.url, type: params.type]
            current[id] = hop
            hopsById[id] << hop
            if (params.wallTime >= start && params.wallTime <= end &&
                    (hop.url ==~ /https?:\/\/.*/)) {
                requests << hop
            }
            break
        case 'Network.responseReceived':
            if (hop) {
                hop.response = params.response
                hop.type = params.type
                hop.expectsExtra = params.hasExtraInfo == true
            }
            break
        case 'Network.responseReceivedExtraInfo':
            extraStatuses[id] << params.statusCode
            break
        case 'Network.requestServedFromCache':
            if (hop) {
                hop.servedFromCache = true
            }
            break
        case 'Network.loadingFailed':
            if (hop) {
                hop.failure = params.canceled ? 'canceled' : 'failed'
            }
            break
    }
}

vars.put('httpRequests', requests.size().toString())
def warmup = props.getProperty('WARMUP_LOOPS', '25').toInteger()
def iteration = vars.getIteration() - warmup
if (iteration <= 0) {
    return
}

def countsFile = props.getProperty('REQUEST_COUNTS_FILE')
if (countsFile) {
    new File(countsFile).append("${prev.sampleLabel}\t${requests.size()}\n", 'UTF-8')
}
def detailsFile = props.getProperty('REQUEST_DETAILS_FILE')
if (!detailsFile) {
    return
}

hopsById.each { id, hops ->
    def expected = hops.findAll { it.expectsExtra }
    def statuses = extraStatuses[id]
    // Missing or unmatched events cannot safely be assigned to redirect hops.
    if (expected.size() == statuses.size()) {
        expected.eachWithIndex { hop, index -> hop.wireStatus = statuses[index] }
    }
}

def applicationTypes = ['Document', 'XHR', 'Fetch', 'EventSource', 'Preflight']
def assetTypes = ['Stylesheet', 'Script', 'Font', 'Image', 'Media', 'Manifest', 'TextTrack']
def lines = requests.collect { hop ->
    def category = 'other'
    if (hop.method == 'OPTIONS' || hop.type in applicationTypes) {
        category = 'application'
    } else if (hop.type in assetTypes) {
        category = 'static-asset'
    }
    def response = hop.response
    def status = hop.wireStatus ?: response?.status
    def delivery = hop.failure ?: 'no-response'
    if (status == 304) {
        delivery = 'revalidated-304'
    } else if (response?.fromServiceWorker) {
        delivery = 'service-worker'
    } else if (hop.servedFromCache || response?.fromDiskCache || response?.fromPrefetchCache) {
        delivery = 'browser-cache'
    } else if (response && hop.expectsExtra && !hop.wireStatus) {
        delivery = 'unknown-status'
    } else if (response) {
        delivery = status == 200 ? 'network-200' : 'network-other'
    }

    [prev.sampleLabel, iteration, category, hop.type ?: '', hop.method,
     hop.url, delivery, status ?: ''].join('\t')
}
if (lines) {
    new File(detailsFile).append(lines.join('\n') + '\n', 'UTF-8')
}
