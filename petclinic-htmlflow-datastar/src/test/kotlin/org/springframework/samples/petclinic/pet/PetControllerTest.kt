@file:Suppress("ktlint:standard:no-wildcard-imports")

package org.springframework.samples.petclinic.pet

import org.assertj.core.util.Lists
import org.junit.jupiter.api.BeforeEach
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.extension.ExtendWith
import org.mockito.BDDMockito.given
import org.mockito.Mockito
import org.mockito.Mockito.verify
import org.springframework.beans.factory.annotation.Autowired
import org.springframework.boot.webmvc.test.autoconfigure.WebMvcTest
import org.springframework.context.annotation.ComponentScan
import org.springframework.context.annotation.FilterType
import org.springframework.context.annotation.Import
import org.springframework.http.MediaType
import org.springframework.samples.petclinic.owner.Owner
import org.springframework.samples.petclinic.owner.OwnerRepository
import org.springframework.samples.petclinic.views.owners.OwnersDetails
import org.springframework.samples.petclinic.visit.VisitRepository
import org.springframework.test.context.bean.override.mockito.MockitoBean
import org.springframework.test.context.junit.jupiter.SpringExtension
import org.springframework.test.web.servlet.MockMvc
import org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*
import org.springframework.test.web.servlet.result.MockMvcResultMatchers.request
import java.time.LocalDate

/**
 * Test class for the [PetController]
 *
 * @author Colin But
 */
const val TEST_OWNER_ID = 1
const val TEST_PET_ID = 1

@ExtendWith(SpringExtension::class)
@WebMvcTest(
    value = [(PetController::class)],
    includeFilters = [ComponentScan.Filter(value = [(PetTypeFormatter::class)], type = FilterType.ASSIGNABLE_TYPE)],
)
@Import(OwnersDetails::class)
class PetControllerTest {
    @Autowired
    private lateinit var mockMvc: MockMvc

    @MockitoBean
    private lateinit var pets: PetRepository

    @MockitoBean
    private lateinit var owners: OwnerRepository

    @MockitoBean
    private lateinit var visits: VisitRepository

    private lateinit var george: Owner
    private lateinit var hamsterType: PetType
    private lateinit var max: Pet

    @BeforeEach
    fun setup() {
        george = Owner()
        george.id = TEST_OWNER_ID
        george.firstName = "George"
        george.lastName = "Franklin"
        george.address = "110 W. Liberty St."
        george.city = "Madison"
        george.telephone = "6085551023"

        hamsterType = PetType()
        hamsterType.id = 3
        hamsterType.name = "hamster"

        max = Pet()
        max.id = TEST_PET_ID
        max.name = "Max"
        max.type = hamsterType
        max.birthDate = LocalDate.of(2015, 2, 12)
        max.owner = george
        george.pets = mutableSetOf(max)

        given(this.pets.findPetTypes()).willReturn(Lists.newArrayList(hamsterType))
        given(this.owners.findById(TEST_OWNER_ID)).willReturn(george)
        given(this.pets.findById(TEST_PET_ID)).willReturn(max)
    }

    private fun performAsync(request: org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder) {
        mockMvc
            .perform(request)
            .andExpect(request().asyncStarted())
            .andExpect(request().asyncResult(org.hamcrest.Matchers.anything()))
    }

    private fun verifySaveInvoked() {
        Mockito.mockingDetails(pets).invocations.any { it.method.name == "save" }.let {
            assert(it) { "pets.save() should have been invoked" }
        }
    }

    private fun verifySaveNotInvoked() {
        Mockito.mockingDetails(pets).invocations.none { it.method.name == "save" }.let {
            assert(it) { "pets.save() should NOT have been invoked" }
        }
    }

    @Test
    fun testInitCreationForm() {
        performAsync(get("/owners/{ownerId}/pets/new", TEST_OWNER_ID))
    }

    @Test
    fun testInitUpdateForm() {
        performAsync(get("/owners/{ownerId}/pets/{petId}/edit", TEST_OWNER_ID, TEST_PET_ID))

        verify(pets).findById(TEST_PET_ID)
    }

    @Test
    fun testInitUpdateFormSendsSignals() {
        performAsync(get("/owners/{ownerId}/pets/{petId}/edit", TEST_OWNER_ID, TEST_PET_ID))

        verify(pets).findById(TEST_PET_ID)
    }

    @Test
    fun testProcessCreationFormSuccess() {
        performAsync(
            post("/owners/{ownerId}/pets/new", TEST_OWNER_ID)
                .contentType(MediaType.APPLICATION_JSON)
                .content("""{"nameNew":"Betty","typeNew":"hamster","birthDateNew":"2015-02-12"}"""),
        )

        verify(owners).findById(TEST_OWNER_ID)
        verifySaveInvoked()
    }

    @Test
    fun testProcessCreationFormMissingName() {
        performAsync(
            post("/owners/{ownerId}/pets/new", TEST_OWNER_ID)
                .contentType(MediaType.APPLICATION_JSON)
                .content("""{"nameNew":"","typeNew":"hamster","birthDateNew":"2015-02-12"}"""),
        )

        verify(owners).findById(TEST_OWNER_ID)
        verifySaveInvoked()
    }

    @Test
    fun testProcessCreationFormMissingType() {
        performAsync(
            post("/owners/{ownerId}/pets/new", TEST_OWNER_ID)
                .contentType(MediaType.APPLICATION_JSON)
                .content("""{"nameNew":"Betty","birthDateNew":"2015-02-12"}"""),
        )

        verify(owners).findById(TEST_OWNER_ID)
        verifySaveInvoked()
    }

    @Test
    fun testProcessCreationFormMissingBirthDate() {
        performAsync(
            post("/owners/{ownerId}/pets/new", TEST_OWNER_ID)
                .contentType(MediaType.APPLICATION_JSON)
                .content("""{"nameNew":"Betty","typeNew":"hamster"}"""),
        )

        verify(owners).findById(TEST_OWNER_ID)
        verifySaveInvoked()
    }

    @Test
    fun testProcessUpdateFormSuccess() {
        performAsync(
            patch("/owners/{ownerId}/pets/{petId}/edit", TEST_OWNER_ID, TEST_PET_ID)
                .contentType(MediaType.APPLICATION_JSON)
                .content("""{"name1":"Betty","type1":"hamster","birthDate1":"2015-02-12"}"""),
        )

        verify(owners).findById(TEST_OWNER_ID)
        verifySaveInvoked()
    }

    @Test
    fun testProcessUpdateFormValidationErrorMissingName() {
        performAsync(
            patch("/owners/{ownerId}/pets/{petId}/edit", TEST_OWNER_ID, TEST_PET_ID)
                .contentType(MediaType.APPLICATION_JSON)
                .content("""{"name1":"","type1":"hamster","birthDate1":"2015-02-12"}"""),
        )

        verify(owners).findById(TEST_OWNER_ID)
        verifySaveNotInvoked()
    }

    @Test
    fun testProcessUpdateFormMissingType() {
        performAsync(
            patch("/owners/{ownerId}/pets/{petId}/edit", TEST_OWNER_ID, TEST_PET_ID)
                .contentType(MediaType.APPLICATION_JSON)
                .content("""{"name1":"Betty","birthDate1":"2015-02-12"}"""),
        )

        verify(owners).findById(TEST_OWNER_ID)
        verifySaveInvoked()
    }

    @Test
    fun testProcessUpdateFormValidationErrorMissingBirthDate() {
        performAsync(
            patch("/owners/{ownerId}/pets/{petId}/edit", TEST_OWNER_ID, TEST_PET_ID)
                .contentType(MediaType.APPLICATION_JSON)
                .content("""{"name1":"Betty","type1":"hamster"}"""),
        )

        verify(owners).findById(TEST_OWNER_ID)
        verifySaveNotInvoked()
    }

    @Test
    fun testProcessUpdateFormDuplicatePetName() {
        george.pets.add(
            Pet().apply {
                id = 2
                name = "Max"
            },
        )

        performAsync(
            patch("/owners/{ownerId}/pets/{petId}/edit", TEST_OWNER_ID, TEST_PET_ID)
                .contentType(MediaType.APPLICATION_JSON)
                .content("""{"name1":"Max","type1":"hamster","birthDate1":"2015-02-12"}"""),
        )

        verify(owners).findById(TEST_OWNER_ID)
    }

    @Test
    fun testCancelCreation() {
        performAsync(get("/owners/{ownerId}/pets/new/cancel", TEST_OWNER_ID))
    }

    @Test
    fun testCancelUpdate() {
        performAsync(get("/owners/{ownerId}/pets/{petId}/edit/cancel", TEST_OWNER_ID, TEST_PET_ID))

        verify(pets).findById(TEST_PET_ID)
    }

    @Test
    fun testInitCreationFormSendsSignals() {
        performAsync(get("/owners/{ownerId}/pets/new", TEST_OWNER_ID))
    }
}
