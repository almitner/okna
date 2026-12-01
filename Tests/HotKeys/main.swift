var access = HotKeyAccess()
var registrations = 0
var releases = 0

func check(_ trusted: Bool, retry: Bool = false, registrations expectedRegistrations: Int, releases expectedReleases: Int) {
    access.update(trusted: trusted, retry: retry, register: { registrations += 1 }, stop: { releases += 1 })
    precondition(registrations == expectedRegistrations && releases == expectedReleases)
}

check(false, registrations: 0, releases: 0)
check(false, retry: true, registrations: 0, releases: 0)
check(true, registrations: 1, releases: 0)
check(true, registrations: 1, releases: 0)
check(true, retry: true, registrations: 2, releases: 0)
check(false, registrations: 2, releases: 1)
check(false, retry: true, registrations: 2, releases: 1)
check(true, registrations: 3, releases: 1)
print("Проверки регистрации сочетаний при смене разрешения прошли.")
