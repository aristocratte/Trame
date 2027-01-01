import { CircleAlert } from "lucide-react";
import { Component, type ReactNode } from "react";
import { Button } from "./buttons.tsx";
import { Empty } from "./parts.tsx";

type State = { error: Error | undefined; about: unknown };

/** A mistake of ours on a page stays on that page: the rest of the window goes on. @param about what the page shows: another one gets another chance */
export class Mended extends Component<{ about: unknown; children: ReactNode }, State> {
  override state: State = { error: undefined, about: this.props.about };
  static getDerivedStateFromError = (error: Error): Partial<State> => ({ error });
  static getDerivedStateFromProps = ({ about }: { about: unknown }, state: State): Partial<State> | null => (about === state.about ? null : { about, error: undefined });
  override render() {
    const { error } = this.state;
    return error ? <div style={{ flex: 1, display: "grid", placeItems: "center" }}><Empty icon={CircleAlert} text={`Cette page n’a pas pu s’afficher\u00A0: ${error.message}`}><Button onClick={() => this.setState({ error: undefined })}>Réessayer</Button></Empty></div> : this.props.children;
  }
}
