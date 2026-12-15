import { describe, it, expect, vi } from "vitest";
import Markdown, { enhanceFollowUpQuestions } from "../markdown_hook.js";

function rootWith(html) {
  const root = document.createElement("div");
  root.id = "markdown-body-test";
  root.innerHTML = html;
  document.body.replaceChildren(root);
  return root;
}

describe("enhanceFollowUpQuestions", () => {
  it("turns a stable follow-up questions list into buttons", () => {
    const root = rootWith(`
      <h2>Follow-up questions</h2>
      <ol>
        <li>What makes the Higgs field unlike a mechanical medium?</li>
        <li>Why did ether theories fail experimentally?</li>
        <li>How does Lorentz invariance constrain modern fields?</li>
      </ol>
    `);

    enhanceFollowUpQuestions(root, vi.fn());

    const buttons = root.querySelectorAll("button[data-follow-up-question]");
    expect(buttons).toHaveLength(3);
    expect(root.querySelector("ol")).toBeNull();
    expect(buttons[0].id).toBe("markdown-body-test-follow-up-1");
    expect(buttons[0].dataset.followUpQuestion).toBe(
      "What makes the Higgs field unlike a mechanical medium?",
    );
  });

  it("asks the clicked question through the provided callback", () => {
    const askQuestion = vi.fn();
    const root = rootWith(`
      <h2>Follow-up questions</h2>
      <ol>
        <li>Question one?</li>
        <li>Question two?</li>
        <li>Question three?</li>
      </ol>
    `);

    enhanceFollowUpQuestions(root, askQuestion);
    root.querySelector("#markdown-body-test-follow-up-2").click();

    expect(askQuestion).toHaveBeenCalledWith("Question two?");
    expect(root.querySelector("#markdown-body-test-follow-up-2").disabled).toBe(
      true,
    );
  });

  it("offers read-only visitors existing discussions without offering to post", () => {
    const root = rootWith("<h2>Follow-up questions</h2><ol><li>First?</li><li>Next?</li><li>Last?</li></ol>");
    root.dataset.enhanceFollowUpQuestions = "false";
    root.dataset.existingFollowUpQuestions = JSON.stringify([{ question: "Next?", id: "5" }]);
    const open = vi.fn();
    enhanceFollowUpQuestions(root, open);
    expect(root.querySelectorAll("button")).toHaveLength(1);
    root.querySelector("button").click();
    expect(open).toHaveBeenCalledWith("Next?", "5");
    expect(root.textContent).toContain("Last?");
  });

  it("explains who sees a suggested question before it is sent", () => {
    const root = rootWith("<h2>Follow-up questions</h2><ol><li>First?</li><li>Next?</li><li>Last?</li></ol>");
    root.dataset.followUpAudience = "public";
    enhanceFollowUpQuestions(root, vi.fn());
    const notice = root.querySelector("button").getAttribute("aria-describedby");
    expect(document.getElementById(notice).textContent).toContain("public conversation");
  });

  it("allows retrying a question rejected by the server", async () => {
    const root = rootWith(`
      <h2>Follow-up questions</h2>
      <ol><li>Question one?</li><li>Question two?</li><li>Question three?</li></ol>
    `);
    enhanceFollowUpQuestions(root, vi.fn().mockResolvedValue({ error: "Try again" }));
    const button = root.querySelector("#markdown-body-test-follow-up-1");
    button.click();
    expect(button.getAttribute("aria-busy")).toBe("true");
    await vi.waitFor(() => expect(button.disabled).toBe(false));
    expect(button.hasAttribute("aria-busy")).toBe(false);
    expect(button.textContent).toContain("Ask AI");
  });

  it.each(["markdown-body-2", "outline-markdown-body-2"])(
    "sends the source answer ID from %s without opening a popup",
    (id) => {
      const root = rootWith("");
      root.id = id;
      root.dataset.followUpNodeId = "2";
      root.dataset.md = "# An answer\n\n## Follow-up questions\n\n1. Question one?\n2. Question two?\n3. Question three?";
      root.dataset.bodyOnly = "true";
      const hook = { el: root, pushEvent: vi.fn() };
      Markdown.mounted.call(hook);
      root.querySelector(`#${id}-follow-up-1`).click();
      expect(hook.pushEvent).toHaveBeenCalledWith(
        "reply-and-answer",
        { node_id: "2", vertex: { content: "Question one?" } },
        expect.any(Function),
      );
      expect(root.querySelector("[popover], [role='dialog']")).toBeNull();
    },
  );

  it("does not convert lists without exactly three questions", () => {
    const root = rootWith(`
      <h2>Follow-up questions</h2>
      <ol>
        <li>Question one?</li>
        <li>Question two?</li>
      </ol>
    `);

    enhanceFollowUpQuestions(root, vi.fn());

    expect(
      root.querySelectorAll("button[data-follow-up-question]"),
    ).toHaveLength(0);
    expect(root.querySelector("ol")).not.toBeNull();
  });

  it("preserves follow-up lists that include extra generated content", () => {
    const root = rootWith(`
      <h2>Follow-up questions</h2>
      <ol>
        <li>Question one?</li>
        <li>Question two?</li>
        <li>Question three?</li>
        <li>Additional context that should remain visible.</li>
      </ol>
    `);

    enhanceFollowUpQuestions(root, vi.fn());

    expect(
      root.querySelectorAll("button[data-follow-up-question]"),
    ).toHaveLength(0);
    expect(root.querySelector("ol")).not.toBeNull();
    expect(root.textContent).toContain(
      "Additional context that should remain visible.",
    );
  });

  it("does not convert unrelated lists", () => {
    const root = rootWith(`
      <h2>Reasons to care</h2>
      <ol>
        <li>Question one?</li>
        <li>Question two?</li>
        <li>Question three?</li>
      </ol>
    `);

    enhanceFollowUpQuestions(root, vi.fn());

    expect(
      root.querySelectorAll("button[data-follow-up-question]"),
    ).toHaveLength(0);
    expect(root.querySelector("ol")).not.toBeNull();
  });

  it("supports legacy exploration headings and strips bold labels", () => {
    const root = rootWith(`
      <h2>Deepen Your Exploration</h2>
      <p>Consider these avenues of inquiry:</p>
      <ol>
        <li><strong>The Vacuum:</strong> What would happen if the Higgs field changed state?</li>
        <li><strong>Everyday Mass:</strong> Where does most proton mass originate?</li>
        <li><strong>Cosmic Coincidence:</strong> Why is the Higgs boson mass theoretically puzzling?</li>
      </ol>
    `);

    enhanceFollowUpQuestions(root, vi.fn());

    const buttons = root.querySelectorAll("button[data-follow-up-question]");
    expect(buttons).toHaveLength(3);
    expect(buttons[0].dataset.followUpQuestion).toBe(
      "What would happen if the Higgs field changed state?",
    );
  });

  it("does not include rendered link domain badges in question text", () => {
    const root = rootWith(`
      <h2>Follow-up questions</h2>
      <ol>
        <li>What does <a href="https://example.com">vacuum decay<span class="link-domain">example.com</span></a> imply?</li>
        <li>Question two?</li>
        <li>Question three?</li>
      </ol>
    `);

    enhanceFollowUpQuestions(root, vi.fn());

    expect(
      root.querySelector("#markdown-body-test-follow-up-1").dataset
        .followUpQuestion,
    ).toBe("What does vacuum decay imply?");
  });

  it("opens an existing discussion without submitting another question", () => {
    const askQuestion = vi.fn();
    const root = rootWith(`
      <h2>Follow-up questions</h2>
      <ol>
        <li>Question one?</li>
        <li>Question two?</li>
        <li>Question three?</li>
      </ol>
    `);
    root.setAttribute(
      "data-existing-follow-up-questions",
      JSON.stringify([{question: " question TWO? ", id: "42"}]),
    );

    enhanceFollowUpQuestions(root, askQuestion);

    const button = root.querySelector("#markdown-body-test-follow-up-2");
    expect(button.disabled).toBe(false);
    expect(button.dataset.followUpQuestionAsked).toBe("true");
    expect(button.textContent).toContain("Read discussion");

    button.click();
    expect(askQuestion).toHaveBeenCalledWith("Question two?", "42");
  });

  it("can leave follow-up questions as regular markdown in reader mode", () => {
    const root = rootWith(`
      <p>Main answer remains.</p>
      <h2>Follow-up questions</h2>
      <ol>
        <li>Question one?</li>
        <li>Question two?</li>
        <li>Question three?</li>
      </ol>
    `);

    expect(
      root.querySelectorAll("button[data-follow-up-question]"),
    ).toHaveLength(0);
    expect(root.textContent).toContain("Follow-up questions");
    expect(root.textContent).toContain("Question one?");
    expect(root.querySelector("ol")).not.toBeNull();
  });
});
