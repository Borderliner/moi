import org.gradle.api.GradleException

// Parse the production methods without starting Gradle or resolving a network dependency.
def script = new GroovyShell().parse(new File(args[0]))
def sample = { dir, content ->
    def file = new File(args[1], dir + '/example.aar')
    file.parentFile.mkdirs()
    file.setText(content, 'UTF-8')
    [moduleVersion: [id: 'demo:widget:1.0'], file: file]
}
def first = sample('first', 'abc')
def other = sample('other', 'abc')
def key = 'demo:widget:1.0/example.aar'
assert script.artifactHashes([first, first, other]) ==
    [(key): 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad']
try {
    script.artifactHashes([first, sample('changed', 'xyz')])
    assert false : 'Accepted different bytes for the same Maven artifact'
} catch (GradleException expected) {
    assert expected.message.contains(key)
}
println 'PASS Maven artifact identity'
